-- Food Alert: popup + repeating sound when a food buff wears off, until you click OK.
local ADDON = ...

local FOOD_ICON_PATH = "interface\\icons\\spell_misc_food"
local FOOD_ICON_ID = 136000
local EATING = { ["Food"] = true, ["Food & Drink"] = true }
local EXPIRY_SLACK = 5 -- a buff gone within this many seconds of its end time counts as "expired"

local DEFAULTS = { enabled = true, interval = 5, death = true, learned = {} }

local db
local tracked = {}       -- key -> { name, icon, exp }
local eatingSeen = {}    -- spellIds present when eating started (not food buffs)
local wasEating = false
local eatingEnd = 0
local quietUntil = 0
local ticker
local lostEarly = nil    -- { names, icon, time }: food buffs removed early (death can strip them just before PLAYER_DEAD)

local function Print(msg) print("|cffffb000Food Alert:|r " .. msg) end

---------------------------------------------------------------------------
-- Aura reading (Forever: C_UnitAuras; UnitAura can fail internally there)
---------------------------------------------------------------------------
local function AurasSecret()
    return C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()
end

local function GetBuff(i)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if ok and a then
            return a.name, a.icon, a.duration, a.expirationTime, a.spellId, a.sourceUnit
        end
        return nil
    elseif UnitAura then
        local name, icon, _, _, duration, exp, source, _, _, spellId = UnitAura("player", i, "HELPFUL")
        return name, icon, duration, exp, spellId, source
    end
end

local function IsFoodBuff(name, icon, spellId)
    if name == "Well Fed" then return true end
    if spellId and db.learned[spellId] then return true end
    if icon == FOOD_ICON_ID then return true end
    if type(icon) == "string" and icon:lower() == FOOD_ICON_PATH then return true end
    return false
end

-- Returns food buffs, eating flag, and all buffs by spellId; nil if auras can't be read now.
local function Scan()
    if AurasSecret() then return nil end
    local food, all, eating = {}, {}, false
    for i = 1, 40 do
        local name, icon, duration, exp, spellId, source = GetBuff(i)
        if not name then break end
        if EATING[name] then eating = true end
        if spellId then all[spellId] = { name = name, icon = icon, duration = duration, exp = exp, source = source } end
        if IsFoodBuff(name, icon, spellId) then
            food[spellId or name] = { name = name, icon = icon, exp = exp or 0 }
        end
    end
    return food, eating, all
end

---------------------------------------------------------------------------
-- Popup
---------------------------------------------------------------------------
local popup = CreateFrame("Frame", "FoodAlertPopup", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
popup:SetSize(340, 150)
popup:SetPoint("CENTER", 0, 180)
popup:SetFrameStrata("FULLSCREEN_DIALOG")
popup:SetToplevel(true)
popup:SetClampedToScreen(true)
popup:SetMovable(true)
popup:EnableMouse(true)
popup:RegisterForDrag("LeftButton")
popup:SetScript("OnDragStart", popup.StartMoving)
popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
if popup.SetBackdrop then
    popup:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
end
popup:Hide()

popup.icon = popup:CreateTexture(nil, "ARTWORK")
popup.icon:SetSize(40, 40)
popup.icon:SetPoint("TOPLEFT", 24, -24)

popup.title = popup:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
popup.title:SetPoint("TOPLEFT", popup.icon, "TOPRIGHT", 12, -2)
popup.title:SetPoint("RIGHT", -20, 0)
popup.title:SetJustifyH("LEFT")
popup.title:SetText("Food buff expired!")
popup.title:SetTextColor(1, 0.3, 0.2)

popup.text = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
popup.text:SetPoint("TOPLEFT", popup.title, "BOTTOMLEFT", 0, -6)
popup.text:SetPoint("RIGHT", -20, 0)
popup.text:SetJustifyH("LEFT")

popup.ok = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
popup.ok:SetSize(120, 28)
popup.ok:SetPoint("BOTTOM", 0, 20)
popup.ok:SetText(OKAY or "OK")

local function StopSound()
    if ticker then ticker:Cancel(); ticker = nil end
end

local function PlayAlert()
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
end

popup.ok:SetScript("OnClick", function()
    StopSound()
    popup:Hide()
end)

local function ShowAlert(names, icon, died)
    popup.icon:SetTexture(icon or FOOD_ICON_ID)
    if died then
        popup.title:SetText("You died: food buff lost!")
        popup.text:SetText(table.concat(names, ", ") .. " is gone.\nEat again after you res!")
    else
        popup.title:SetText("Food buff expired!")
        popup.text:SetText(table.concat(names, ", ") .. " wore off.\nEat again!")
    end
    popup:Show()
    PlayAlert()
    if FlashClientIcon then FlashClientIcon() end
    StopSound()
    if db.interval and db.interval > 0 then
        ticker = C_Timer.NewTicker(db.interval, function()
            if popup:IsShown() then PlayAlert() else StopSound() end
        end)
    end
end

---------------------------------------------------------------------------
-- Detection
---------------------------------------------------------------------------
local function Update(allowAlert)
    local food, eating, all = Scan()
    if not food then return end -- auras hidden right now; keep the old state
    local now = GetTime()

    -- Learn food buffs: a new long buff from yourself that shows up while eating
    -- (or just after) and is not one of your own spells.
    if eating and not wasEating then
        wipe(eatingSeen)
        for id in pairs(all) do eatingSeen[id] = true end
    end
    if not eating and wasEating then eatingEnd = now end
    wasEating = eating
    if eating or now - eatingEnd < 15 then
        for id, a in pairs(all) do
            if not eatingSeen[id] and not EATING[a.name] and not db.learned[id]
                and (a.duration or 0) >= 60
                and (a.source == nil or a.source == "player")
                and not (IsPlayerSpell and IsPlayerSpell(id)) then
                db.learned[id] = a.name
                food[id] = { name = a.name, icon = a.icon, exp = a.exp or 0 }
            end
        end
    end

    if allowAlert and db.enabled and now >= quietUntil then
        local dead = UnitIsDeadOrGhost("player")
        local expired, early, icon = {}, {}, nil
        for key, old in pairs(tracked) do
            if not food[key] then
                if old.exp == 0 or now >= old.exp - EXPIRY_SLACK then
                    expired[#expired + 1] = old.name
                else
                    early[#early + 1] = old.name
                end
                icon = icon or old.icon
            end
        end
        if dead then
            for _, n in ipairs(early) do expired[#expired + 1] = n end
            if #expired > 0 and db.death then ShowAlert(expired, icon, true) end
        elseif #expired > 0 then
            ShowAlert(expired, icon)
        elseif #early > 0 then
            -- Cancelled or replaced... or about to die: PLAYER_DEAD checks this.
            lostEarly = { names = early, icon = icon, time = now }
        end
    end

    tracked = food
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterUnitEvent("UNIT_AURA", "player")
ev:RegisterEvent("PLAYER_DEAD")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        FoodAlertDB = FoodAlertDB or {}
        db = FoodAlertDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = type(v) == "table" and {} or v end
        end
        Print("loaded. Type /foodalert test to try it.")
    elseif not db then
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Loading screens can briefly hide auras: only alert for buffs whose time is really up.
        local food = Scan()
        if food then
            local now, gone, icon = GetTime(), {}, nil
            for key, old in pairs(tracked) do
                if not food[key] and old.exp > 0 and now >= old.exp - EXPIRY_SLACK then
                    gone[#gone + 1] = old.name; icon = icon or old.icon
                end
            end
            if #gone > 0 and db.enabled and not UnitIsDeadOrGhost("player") then ShowAlert(gone, icon) end
        end
        quietUntil = GetTime() + 3
        Update(false)
    elseif event == "PLAYER_DEAD" then
        local had = next(tracked) ~= nil
        Update(true) -- shows the "you died" alert if death took a food buff
        if had or not lostEarly or GetTime() - lostEarly.time > 2 then return end
        -- The buff was stripped a moment before the death event.
        if db.enabled and db.death then ShowAlert(lostEarly.names, lostEarly.icon, true) end
        lostEarly = nil
    else
        Update(true)
    end
end)

-- Backup check once a second, in case an aura event is missed or auras were hidden.
local elapsed = 0
ev:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 1 then return end
    elapsed = 0
    if not db or not next(tracked) then return end
    local now = GetTime()
    for _, old in pairs(tracked) do
        if old.exp > 0 and now >= old.exp then Update(true) return end
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_FOODALERT1 = "/foodalert"
SLASH_FOODALERT2 = "/fa"
SlashCmdList.FOODALERT = function(msg)
    local cmd, arg = strsplit(" ", strtrim(msg or ""):lower(), 2)
    if cmd == "test" then
        ShowAlert({ "Well Fed (test)" }, FOOD_ICON_ID)
    elseif cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        Print("alerts " .. (db.enabled and "ON" or "OFF"))
    elseif cmd == "repeat" then
        local n = tonumber(arg)
        if arg == "off" then n = 0 end
        if n and n >= 0 then
            db.interval = n
            Print(n > 0 and ("sound repeats every " .. n .. " seconds") or "sound plays once")
        else
            Print("usage: /foodalert repeat <seconds> or /foodalert repeat off")
        end
    elseif cmd == "death" then
        if arg == "on" or arg == "off" then db.death = (arg == "on") else db.death = not db.death end
        Print("alert when you die with food on: " .. (db.death and "ON" or "OFF"))
    elseif cmd == "status" then
        local now, any = GetTime(), false
        for _, b in pairs(tracked) do
            any = true
            local left = b.exp > 0 and math.floor((b.exp - now) / 60) .. " min left" or "no timer"
            Print(b.name .. ": " .. left)
        end
        if not any then Print("no food buff on you right now") end
    elseif cmd == "list" then
        local any = false
        for id, name in pairs(db.learned) do any = true; Print("learned: " .. name .. " (" .. id .. ")") end
        if not any then Print("no extra food buffs learned (Well Fed is always watched)") end
    elseif cmd == "forget" then
        wipe(db.learned)
        Print("forgot learned food buffs")
    else
        Print("alerts " .. (db.enabled and "ON" or "OFF") .. ", death alert " .. (db.death and "ON" or "OFF")
            .. ", sound repeats every " .. (db.interval or 0) .. "s")
        Print("/foodalert test | on | off | death on|off | repeat <sec>|off | status | list | forget")
    end
end
