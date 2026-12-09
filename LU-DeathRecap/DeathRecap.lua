-- LU - Death Recap v1.0: shows what killed you (retail-style death recap) for WotLK 3.3.5a
-- Author: Lost Unison. Standalone, no required addons. Optional skin for ElvUI or LU - UI.
local PREFIX = "|cffff4040LU Death Recap:|r "
local function Print(m) DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. m) end

local KEEP_SECONDS = 20   -- how far back events are kept before a death
local KEEP_EVENTS  = 40   -- max events stored per death
local KEEP_DEATHS  = 10   -- deaths kept in history

DeathRecapDB = type(DeathRecapDB) == "table" and DeathRecapDB or {}
local function UIAddon() return _G.LUUI or _G.ElvUI end
local function DB()
    if type(DeathRecapDB.deaths) ~= "table" then DeathRecapDB.deaths = {} end
    if type(DeathRecapDB.nextID) ~= "number" then DeathRecapDB.nextID = 1 end
    if DeathRecapDB.chat == nil then DeathRecapDB.chat = true end
    return DeathRecapDB
end

local SCHOOLS = { [1] = "Physical", [2] = "Holy", [4] = "Fire", [8] = "Nature", [16] = "Frost", [32] = "Shadow", [64] = "Arcane" }
local function SchoolName(s)
    if not s then return nil end
    if SCHOOLS[s] then return SCHOOLS[s] end
    local t = {}
    for bitv, name in pairs(SCHOOLS) do if bit.band(s, bitv) ~= 0 then t[#t + 1] = name end end
    table.sort(t)
    return #t > 0 and table.concat(t, "/") or nil
end

local ENV_NAMES = { DROWNING = "Drowning", FALLING = "Falling", FATIGUE = "Fatigue", FIRE = "Fire", LAVA = "Lava", SLIME = "Slime" }
local ENV_ICONS = {
    DROWNING = "Interface\\Icons\\Spell_Shadow_DemonBreath", FALLING = "Interface\\Icons\\Ability_Rogue_QuickRecovery",
    FATIGUE = "Interface\\Icons\\Spell_Nature_Sleep", FIRE = "Interface\\Icons\\Spell_Fire_Fire",
    LAVA = "Interface\\Icons\\Spell_Fire_Volcano", SLIME = "Interface\\Icons\\Spell_Nature_AbolishMagic",
}
local MELEE_ICON = "Interface\\Icons\\INV_Sword_04"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local function Short(n)
    n = n or 0
    if n >= 1000000 then return string.format("%.1fm", n / 1000000) end
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    return tostring(n)
end

local function Comma(n)
    local s = tostring(n or 0)
    local k
    repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
    return s
end

-- ---------- recording ----------
local buffer = {}
local playerGUID

local function Push(e)
    local now = GetTime()
    e.t = now
    e.hp, e.hpMax = UnitHealth("player"), UnitHealthMax("player")
    buffer[#buffer + 1] = e
    while buffer[1] and (now - buffer[1].t > KEEP_SECONDS or #buffer > KEEP_EVENTS) do
        table.remove(buffer, 1)
    end
end

local DAMAGE = { SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true, DAMAGE_SHIELD = true, DAMAGE_SPLIT = true }
local MISSED = { SPELL_MISSED = true, SPELL_PERIODIC_MISSED = true, RANGE_MISSED = true, DAMAGE_SHIELD_MISSED = true }
local HEALS  = { SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true }

local function OnCombatLog(...)
    local _, sub, _, srcName, _, dstGUID = ...
    if not playerGUID or dstGUID ~= playerGUID then return end
    local src = srcName or "Unknown"

    if sub == "SWING_DAMAGE" then
        local amount, overkill, school, resisted, blocked, absorbed, critical, glancing, crushing = select(9, ...)
        Push({ kind = "dmg", src = src, spell = "Melee", icon = MELEE_ICON, amount = amount, overkill = overkill,
               school = school, resisted = resisted, blocked = blocked, absorbed = absorbed,
               crit = critical, glancing = glancing, crushing = crushing })
    elseif DAMAGE[sub] then
        local spellId, spellName, _, amount, overkill, school, resisted, blocked, absorbed, critical, glancing, crushing = select(9, ...)
        Push({ kind = "dmg", src = src, spellId = spellId, spell = spellName, icon = select(3, GetSpellInfo(spellId)),
               amount = amount, overkill = overkill, school = school, resisted = resisted, blocked = blocked,
               absorbed = absorbed, crit = critical, glancing = glancing, crushing = crushing,
               periodic = (sub == "SPELL_PERIODIC_DAMAGE") or nil })
    elseif sub == "ENVIRONMENTAL_DAMAGE" then
        local envType, amount, overkill, school, resisted, blocked, absorbed = select(9, ...)
        Push({ kind = "dmg", src = "Environment", spell = ENV_NAMES[envType] or envType, icon = ENV_ICONS[envType],
               amount = amount, overkill = overkill, school = school, resisted = resisted, blocked = blocked, absorbed = absorbed })
    elseif sub == "SWING_MISSED" then
        local missType, amountMissed = select(9, ...)
        if missType == "ABSORB" then
            Push({ kind = "absorb", src = src, spell = "Melee", icon = MELEE_ICON, amount = amountMissed or 0, missType = missType })
        end
    elseif MISSED[sub] then
        local spellId, spellName, school, missType, amountMissed = select(9, ...)
        if missType == "ABSORB" or missType == "RESIST" or missType == "BLOCK" then
            Push({ kind = "absorb", src = src, spellId = spellId, spell = spellName, icon = select(3, GetSpellInfo(spellId)),
                   amount = amountMissed or 0, school = school, missType = missType })
        end
    elseif HEALS[sub] then
        local spellId, spellName, _, amount, overheal, _, critical = select(9, ...)
        if amount and overheal and amount > overheal then
            Push({ kind = "heal", src = src, spellId = spellId, spell = spellName, icon = select(3, GetSpellInfo(spellId)),
                   amount = amount - overheal, overheal = overheal, crit = critical })
        end
    end
end

local function KillingBlow(d)
    local last
    for i = #d.events, 1, -1 do
        local e = d.events[i]
        if e.kind == "dmg" then
            if (e.overkill or 0) > 0 then return e end
            last = last or e
        end
    end
    return last
end

local Show -- forward
local function RecordDeath()
    local db = DB()
    local now = GetTime()
    local events = {}
    for i = 1, #buffer do
        local e = buffer[i]
        if now - e.t <= KEEP_SECONDS then
            e.ago = e.t - now
            e.t = nil
            events[#events + 1] = e
        end
    end
    wipe(buffer)
    if #events == 0 then return end
    local _, _, _, diffName = GetInstanceInfo()
    local d = { id = db.nextID, time = time(), zone = GetRealZoneText() or "?", diff = diffName,
                hpMax = UnitHealthMax("player"), events = events }
    db.nextID = db.nextID + 1
    table.insert(db.deaths, d)
    while #db.deaths > KEEP_DEATHS do table.remove(db.deaths, 1) end

    if db.chat then
        local kb = KillingBlow(d)
        local what = kb and string.format("Killed by %s%s for %s", kb.src,
            (kb.spell and kb.spell ~= "Melee") and ("'s " .. kb.spell) or " (melee)", Comma(kb.amount)) or "You died"
        Print(what .. ".  |cff71d5ff|Hdeathrecap:" .. d.id .. "|h[Show Death Recap]|h|r")
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
f:RegisterEvent("PLAYER_DEAD")
f:SetScript("OnEvent", function(self, event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        OnCombatLog(...)
    elseif event == "PLAYER_DEAD" then
        RecordDeath()
    elseif event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        DB()
    end
end)

-- clickable [Show Death Recap] link in chat
hooksecurefunc("SetItemRef", function(link)
    local id = type(link) == "string" and link:match("^deathrecap:(%d+)")
    if id then Show(tonumber(id)) end
end)

-- ---------- window ----------
local NUM_ROWS, ROW_H = 12, 22
local win, current
local UpdateRows

local function FindIndex(id)
    local deaths = DB().deaths
    if not id then return #deaths end
    for i = #deaths, 1, -1 do if deaths[i].id == id then return i end end
end

local function AmountText(e)
    if e.kind == "heal" then return "|cff40ff40+" .. Short(e.amount) .. "|r" end
    if e.kind == "absorb" then return "|cff9a9a9a(" .. Short(e.amount) .. ")|r" end
    local s = "|cffff4040-" .. Short(e.amount) .. "|r"
    if e.crit then s = s .. "|cffffd100*|r" end
    return s
end

function UpdateRows()
    local d = DB().deaths[current]
    local events = d and d.events or {}
    local n = #events
    FauxScrollFrame_Update(win.scroll, n, NUM_ROWS, ROW_H)
    local offset = FauxScrollFrame_GetOffset(win.scroll)
    for i = 1, NUM_ROWS do
        local row = win.rows[i]
        local e = events[offset + i]
        if e then
            row.entry = e
            row.ago:SetText(string.format("%.1fs", e.ago))
            row.icon:SetTexture(e.icon or UNKNOWN_ICON)
            row.amount:SetText(AmountText(e))
            row.spell:SetText(e.spell or "?")
            row.src:SetText(e.src)
            local max = (e.hpMax and e.hpMax > 0) and e.hpMax or 1
            row.hp:SetMinMaxValues(0, max)
            row.hp:SetValue(e.hp or 0)
            local pct = (e.hp or 0) / max
            row.hp:SetStatusBarColor(1 - pct, pct, 0)
            row.hpText:SetText(string.format("%d%%", pct * 100 + 0.5))
            row:Show()
            if GameTooltip:IsOwned(row) then row:GetScript("OnEnter")(row) end
        else
            row.entry = nil
            row:Hide()
        end
    end
end

local function Refresh()
    local deaths = DB().deaths
    local d = deaths[current]
    if not d then
        win.killed:SetText("No deaths recorded yet.")
        win.info:SetText("")
    else
        local kb = KillingBlow(d)
        if kb then
            local over = (kb.overkill or 0) > 0 and (" |cff9a9a9a(" .. Comma(kb.overkill) .. " overkill)|r") or ""
            win.killed:SetText(string.format("Killed by |cffffffff%s|r: |cffff4040%s|r %s%s",
                kb.src, Comma(kb.amount), kb.spell or "", over))
        else
            win.killed:SetText("Death recap")
        end
        win.info:SetText(string.format("Death %d of %d   %s   %s%s", current, #deaths,
            date("%d/%m/%Y %H:%M:%S", d.time), d.zone, d.diff and d.diff ~= "" and (" (" .. d.diff .. ")") or ""))
    end
    if current and current > 1 then win.prev:Enable() else win.prev:Disable() end
    if current and current < #deaths then win.next:Enable() else win.next:Disable() end
    UpdateRows()
    -- scroll to the bottom so the killing blow is visible
    local bar = _G["DeathRecapScrollFrameScrollBar"]
    if bar and win.scroll:IsShown() then
        local _, maxv = bar:GetMinMaxValues()
        bar:SetValue(maxv)
    end
end

local function RowOnEnter(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if e.spellId then
        GameTooltip:SetHyperlink("spell:" .. e.spellId)
        GameTooltip:AddLine(" ")
    else
        GameTooltip:AddLine(e.spell or "?", 1, 1, 1)
    end
    local Y = { 1, 0.82, 0 }
    local function L(a, b, r, g, bl) GameTooltip:AddDoubleLine(a, b, Y[1], Y[2], Y[3], r or 1, g or 1, bl or 1) end
    L("Source:", e.src)
    if e.kind == "heal" then
        L("Healed:", Comma(e.amount) .. (e.crit and " (critical)" or ""), 0.25, 1, 0.25)
        if (e.overheal or 0) > 0 then L("Overheal:", Comma(e.overheal), 0.6, 0.6, 0.6) end
    elseif e.kind == "absorb" then
        L(e.missType == "RESIST" and "Resisted:" or e.missType == "BLOCK" and "Blocked:" or "Absorbed:", Comma(e.amount), 0.6, 0.6, 0.6)
    else
        local flags = {}
        if e.crit then flags[#flags + 1] = "critical" end
        if e.crushing then flags[#flags + 1] = "crushing" end
        if e.glancing then flags[#flags + 1] = "glancing" end
        if e.periodic then flags[#flags + 1] = "periodic" end
        L("Damage:", Comma(e.amount) .. (#flags > 0 and (" (" .. table.concat(flags, ", ") .. ")") or ""), 1, 0.25, 0.25)
        if SchoolName(e.school) then L("School:", SchoolName(e.school)) end
        if (e.overkill or 0) > 0 then L("Overkill:", Comma(e.overkill), 1, 0.5, 0.5) end
        if (e.absorbed or 0) > 0 then L("Absorbed:", Comma(e.absorbed), 0.6, 0.6, 0.6) end
        if (e.resisted or 0) > 0 then L("Resisted:", Comma(e.resisted), 0.6, 0.6, 0.6) end
        if (e.blocked or 0) > 0 then L("Blocked:", Comma(e.blocked), 0.6, 0.6, 0.6) end
    end
    L("Health after:", string.format("%s / %s", Comma(e.hp), Comma(e.hpMax)))
    L("Time:", string.format("%.2f s before death", -e.ago))
    if e.spellId then GameTooltip:AddLine("Shift-click: link spell in chat", 0.5, 0.5, 0.5) end
    GameTooltip:Show()
end

local function RowOnLeave() GameTooltip:Hide() end

local function RowOnClick(self)
    local e = self.entry
    if e and e.spellId and IsModifiedClick("CHATLINK") then
        local link = GetSpellLink(e.spellId)
        if link and not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
    end
end

local function Report()
    local d = DB().deaths[current]
    if not d then return end
    local channel = (GetNumRaidMembers() > 0 and "RAID") or (GetNumPartyMembers() > 0 and "PARTY") or nil
    local lines = {}
    local kb = KillingBlow(d)
    lines[1] = string.format("Death recap (%s): killed by %s%s for %s", UnitName("player"), kb and kb.src or "?",
        kb and kb.spell and kb.spell ~= "Melee" and ("'s " .. kb.spell) or "", Comma(kb and kb.amount))
    local n = 0
    for i = #d.events, 1, -1 do
        local e = d.events[i]
        if e.kind == "dmg" and e ~= kb then
            n = n + 1
            lines[#lines + 1] = string.format("  %.1fs %s - %s (%s)", e.ago,
                (e.spellId and GetSpellLink(e.spellId)) or e.spell or "?", Comma(e.amount), e.src)
            if n == 4 then break end
        end
    end
    for _, l in ipairs(lines) do
        if channel then SendChatMessage(l, channel) else DEFAULT_CHAT_FRAME:AddMessage(l) end
    end
end

local function SkinElvUI()
    local UI = UIAddon()
    if not UI then return end
    local E = unpack(UI)
    local S = E and E:GetModule("Skins", true)
    if not S then return end

    win:StripTextures()
    win:SetTemplate("Transparent")
    S:HandleCloseButton(win.close)
    S:HandleScrollBar(_G["DeathRecapScrollFrameScrollBar"])
    for _, b in ipairs(win.buttons) do S:HandleButton(b) end
    local tex = E.media.normTex
    for i = 1, NUM_ROWS do
        local row = win.rows[i]
        row.icon:SetTexCoord(unpack(E.TexCoords))
        local hl = row:GetHighlightTexture()
        hl:SetTexture(1, 1, 1, 0.1)
        hl:SetAllPoints(row)
        if tex then row.hp:SetStatusBarTexture(tex) end
        row.hpBG:SetTexture(0, 0, 0, 0)
        row.hp:CreateBackdrop("Default")
    end
end

local function BuildWindow()
    win = CreateFrame("Frame", "DeathRecapFrame", UIParent)
    win:SetWidth(600); win:SetHeight(400)
    win:SetPoint("CENTER", 0, 60)
    win:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
        insets = {left = 11, right = 12, top = 12, bottom = 11}})
    win:EnableMouse(true); win:SetMovable(true); win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetFrameStrata("DIALOG")
    win:Hide()
    tinsert(UISpecialFrames, "DeathRecapFrame")

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16); title:SetText("Death Recap")

    win.close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    win.close:SetPoint("TOPRIGHT", -6, -6)

    win.killed = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.killed:SetPoint("TOPLEFT", 22, -42); win.killed:SetPoint("RIGHT", -22, 0)
    win.killed:SetJustifyH("LEFT")

    win.info = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.info:SetPoint("TOPLEFT", win.killed, "BOTTOMLEFT", 0, -4)
    win.info:SetTextColor(0.7, 0.7, 0.7)

    -- headers
    local function Head(text, x)
        local fs = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", 22 + x, -78); fs:SetText(text)
    end
    Head("Time", 0); Head("Amount", 70); Head("Ability", 140); Head("Source", 290); Head("Health", 420)

    win.rows = {}
    for i = 1, NUM_ROWS do
        local row = CreateFrame("Button", "DeathRecapRow" .. i, win)
        row:SetHeight(ROW_H); row:SetWidth(530)
        row:SetPoint("TOPLEFT", 20, -94 - (i - 1) * ROW_H)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

        local function FS(w, x, template)
            local fs = row:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
            fs:SetPoint("LEFT", x, 0); fs:SetWidth(w); fs:SetHeight(ROW_H); fs:SetJustifyH("LEFT")
            return fs
        end
        row.ago = FS(44, 2)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetWidth(18); row.icon:SetHeight(18); row.icon:SetPoint("LEFT", 48, 0)
        row.amount = FS(70, 72)
        row.spell = FS(146, 142)
        row.src = FS(126, 292)

        row.hp = CreateFrame("StatusBar", nil, row)
        row.hp:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        row.hp:SetWidth(100); row.hp:SetHeight(12); row.hp:SetPoint("LEFT", 422, 0)
        row.hpBG = row.hp:CreateTexture(nil, "BACKGROUND")
        row.hpBG:SetAllPoints(row.hp); row.hpBG:SetTexture(0, 0, 0, 0.5)
        row.hpText = row.hp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.hpText:SetPoint("CENTER")

        row:SetScript("OnEnter", RowOnEnter)
        row:SetScript("OnLeave", RowOnLeave)
        row:SetScript("OnClick", RowOnClick)
        win.rows[i] = row
    end

    local sf = CreateFrame("ScrollFrame", "DeathRecapScrollFrame", win, "FauxScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", win.rows[1], "TOPLEFT", 0, 0)
    sf:SetPoint("BOTTOMRIGHT", win.rows[NUM_ROWS], "BOTTOMRIGHT", 22, 0)
    sf:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, UpdateRows)
    end)
    win.scroll = sf
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(self, delta)
        local bar = _G["DeathRecapScrollFrameScrollBar"]
        if bar and sf:IsShown() then bar:SetValue(bar:GetValue() - delta * ROW_H * 2) end
    end)

    win.buttons = {}
    local function Btn(text, w, point, x, fn)
        local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
        b:SetWidth(w); b:SetHeight(22); b:SetText(text)
        b:SetPoint(point, x, 18); b:SetScript("OnClick", fn)
        win.buttons[#win.buttons + 1] = b
        return b
    end
    win.prev = Btn("< Previous", 100, "BOTTOMLEFT", 20, function() current = current - 1; Refresh() end)
    win.next = Btn("Next >", 100, "BOTTOMLEFT", 126, function() current = current + 1; Refresh() end)
    Btn("Report", 90, "BOTTOMRIGHT", -20, Report)

    local ok, err = pcall(SkinElvUI)
    if not ok then Print("UI skin failed: " .. tostring(err)) end
end

function Show(id)
    if not win then BuildWindow() end
    current = FindIndex(id) or #DB().deaths
    win:Show()
    Refresh()
end

local function Toggle()
    if win and win:IsShown() then win:Hide() else Show() end
end

-- "Recap" button under the Release Spirit popup
local recapBtn
local function AttachToDeathPopup()
    if not StaticPopup_FindVisible then return end
    local dialog = StaticPopup_FindVisible("DEATH")
    if not dialog or #DB().deaths == 0 then return end
    if not recapBtn then
        recapBtn = CreateFrame("Button", "DeathRecapPopupButton", UIParent, "UIPanelButtonTemplate")
        recapBtn:SetWidth(120); recapBtn:SetHeight(22)
        recapBtn:SetText("Death Recap")
        recapBtn:SetFrameStrata("DIALOG")
        recapBtn:SetScript("OnClick", function() Show() end)
        recapBtn:SetScript("OnUpdate", function(self)
            local p = self.dialog
            if not (p and p:IsShown() and p.which == "DEATH") then self:Hide() end
        end)
        if UIAddon() then
            pcall(function()
                local E = unpack(UIAddon())
                local S = E:GetModule("Skins", true)
                if S then S:HandleButton(recapBtn) end
            end)
        end
    end
    recapBtn.dialog = dialog
    recapBtn:ClearAllPoints()
    recapBtn:SetPoint("TOP", dialog, "BOTTOM", 0, -4)
    recapBtn:Show()
end
hooksecurefunc("StaticPopup_Show", function(which)
    if which == "DEATH" then AttachToDeathPopup() end
end)

SLASH_DEATHRECAP1 = "/recap"
SLASH_DEATHRECAP2 = "/deathrecap"
SlashCmdList["DEATHRECAP"] = function(arg)
    arg = (arg or ""):lower()
    local db = DB()
    if arg == "" or arg == "show" then Toggle()
    elseif arg == "chat" then db.chat = not db.chat; Print("chat message on death " .. (db.chat and "on" or "off"))
    elseif arg == "clear" then wipe(db.deaths); Print("history cleared"); if win and win:IsShown() then Show() end
    else Print("/recap (window), /recap chat (toggle death message), /recap clear") end
end
