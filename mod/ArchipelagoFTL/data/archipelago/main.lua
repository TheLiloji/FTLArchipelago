local MOD_NAME = "ArchipelagoFTL"
local MOD_VERSION = "0.7.0"
_G.apModVersion = MOD_VERSION
local TAG = "[AP] "

local function apLog(message)
    log(TAG .. message)
end

-- Game hooks must never throw into Hyperspace, but a failure there is a bug worth seeing in the log.
function apTry(tag, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        log(tag .. "error: " .. tostring(err))
    end
end

apLog(MOD_NAME .. " " .. MOD_VERSION .. " loaded (Hyperspace " .. tostring(Hyperspace.version) .. ")")

script.on_load(function()
    apLog("on_load: ready, waiting for a run to start")
end)

script.on_init(function(newGame)
    if newGame then
        apLog("on_init: new run started")
    else
        apLog("on_init: saved run loaded")
    end
end)

-- Without our module (Hyperspace's own library), Lua sees none of the home screen's windows but the hangar. The
-- mod then guesses from the clicks on FTL's own buttons, which stand at the same place in every language: STATS,
-- OPTIONS and CREDITS open their screen, NEW GAME may ask a question first. The guess ends where each screen is
-- closed: Escape, Stats' CLOSE, Options' DONE, any click on the credits or on the question.
local guessedScreen = nil
-- Options open a window of their own (the languages, the keys): Escape then closes only that one.
local guessedSub = nil
local MENU_ROWS = { { 348, 382, "question" }, { 460, 500, "stats" }, { 518, 558, "options" }, { 576, 615, "credits" } }
local CLOSERS = {
    stats = { x = 1060, y = 615, w = 180, h = 75 },
    options = { x = 900, y = 430, w = 135, h = 56 },
}
local OPTION_WINDOWS = {
    { x = 245, y = 391, w = 395, h = 26, sub = "languages" },
    { x = 650, y = 357, w = 390, h = 26, sub = "keys" },
}
local KEYS_CLOSE = { x = 1070, y = 610, w = 130, h = 50 }

-- FTL's list of languages: buttons clickable 254 wide and 24 high, 37 apart; eleven from y 187 (their centres),
-- ten from y 205 under Multiverse (measured to the pixel on Windows).
local function languageButtonAt(x, y)
    if x < 514 or x > 768 then return false end
    local multiverse = _G.apGameName == "FTL Multiverse"
    local first, count = multiverse and 205 or 187, multiverse and 10 or 11
    for index = 0, count - 1 do
        local centre = first + index * 37
        if y >= centre - 12 and y <= centre + 12 then return true end
    end
    return false
end

-- FTL's welcome window opens over the home screen of a profile it has never seen. Without the module Lua cannot
-- see it, and FTL's setting for it stays off: a profile the mod has never seen is taken as new, until the window's
-- only choice (or the key 1, or Enter) closes it.
local welcomeOpen = nil
-- FTL answers only on the text of its choice, "1. Continue...": measured to the pixel on Windows, per language
-- of the game (one line higher where the text is shorter).
local WELCOME_CHOICES = {
    en = { y = 380, w = 106 }, fr = { y = 380, w = 114 }, de = { y = 360, w = 92 },
    es = { y = 360, w = 116 }, it = { y = 360, w = 106 }, pt = { y = 360, w = 116 },
}
local function welcomeChoice()
    local ok, language = pcall(function() return tostring(Hyperspace.Settings.language) end)
    local code = ok and language:sub(1, 2):lower() or "en"
    local choice = WELCOME_CHOICES[code] or { y = 360, w = 92, h = 52 }
    return { x = 352, y = choice.y, w = choice.w, h = choice.h or 32 }
end
local function welcomeGuessed()
    if welcomeOpen == nil then
        local ok, seen = pcall(function() return Hyperspace.metaVariables.ap_profile_seen end)
        if not ok then
            welcomeOpen = false
        else
            -- With the module the window itself is read (apNetMenuWindowOpen): no guess.
            local _, open = pcall(function() return Hyperspace.App.menu.optionScreen.bOpen end)
            welcomeOpen = seen ~= 1 and type(open) ~= "boolean"
            pcall(function() Hyperspace.metaVariables.ap_profile_seen = 1 end)
        end
    end
    return welcomeOpen == true
end

local function inside(area, x, y)
    return x >= area.x and x <= area.x + area.w and y >= area.y and y <= area.y + area.h
end

local function screensVisible()
    local ok, open = pcall(function() return Hyperspace.App.menu.optionScreen.bOpen end)
    return ok and type(open) == "boolean"
end

local function homeShown()
    local ok, shown = pcall(function()
        local menu = Hyperspace.App.menu
        return menu.bOpen == true and menu.shipBuilder.bOpen ~= true
    end)
    return ok and shown
end

function apMenuGuessClick(x, y)
    if welcomeOpen == true then
        local choice = welcomeChoice()
        if x >= choice.x and x <= choice.x + choice.w and y >= choice.y and y <= choice.y + choice.h then
            welcomeOpen = false
        end
        return
    end
    -- A window of the mod (the missing module, the seed question, Saves) takes the click itself.
    if _G.apConnectQuestionOpen and apConnectQuestionOpen() then return end
    if screensVisible() or not homeShown() then
        guessedScreen, guessedSub = nil, nil
        return
    end
    if guessedSub == "languages" then
        -- Only a language picked closes the list: a click beside it or between two buttons does nothing in FTL.
        if languageButtonAt(x, y) then guessedSub = nil end
        return
    elseif guessedSub == "keys" then
        if inside(KEYS_CLOSE, x, y) then guessedSub = nil end
        return
    end
    if guessedScreen ~= nil then
        local closer = CLOSERS[guessedScreen]
        if closer == nil or inside(closer, x, y) then
            guessedScreen = nil
        elseif guessedScreen == "options" then
            for _, window in ipairs(OPTION_WINDOWS) do
                if inside(window, x, y) then guessedSub = window.sub end
            end
        end
        return
    end
    if x < 780 or x > 1240 then return end
    for _, row in ipairs(MENU_ROWS) do
        if y >= row[1] and y <= row[2] then
            guessedScreen = row[3]
            return
        end
    end
end

function apMenuGuessReset()
    guessedScreen, guessedSub, welcomeOpen = nil, nil, nil
end

-- The mod with Multiverse and the one without save under the same names (and every FTL of a Windows account shares
-- one save folder): a run of the other build crashes FTL while it loads, before any Lua runs. Each run marks the
-- profile with its build, and CONTINUE refuses the other build's run, saying why.
local CONTINUE_ROW = { 288, 326 }

local function edition()
    return _G.apGameName == "FTL Multiverse" and 2 or 1
end

script.on_init(function()
    pcall(function() Hyperspace.metaVariables.ap_run_edition = edition() end)
end)

function apSavedRunOtherBuild()
    local ok, value = pcall(function() return Hyperspace.metaVariables.ap_run_edition end)
    value = ok and math.floor(tonumber(value) or 0) or 0
    return value ~= 0 and value ~= edition()
end

local function refuseOtherBuildContinue(x, y)
    if x < 780 or x > 1240 or y < CONTINUE_ROW[1] or y > CONTINUE_ROW[2] then return false end
    if not homeShown() or apMenuSubScreen() or not apSavedRunOtherBuild() then return false end
    log("[AP] CONTINUE refused: the saved run comes from the other build of the mod")
    if _G.apNotifyStatus then
        apNotifyStatus(apT(edition() == 2 and "menu.continue.other_vanilla" or "menu.continue.other_mv"))
    end
    return true
end

script.on_internal_event(Defines.InternalEvents.ON_MOUSE_L_BUTTON_DOWN, function(x, y)
    -- In a window of another size, the event carries window pixels: the game's own position is the one to compare.
    local px, py = apMousePosition(x, y)
    local okRefuse, refused = pcall(refuseOtherBuildContinue, px, py)
    if okRefuse and refused then
        return Defines.Chain.PREEMPT
    end
    apTry("[AP] menu guess: ", apMenuGuessClick, px, py)
    return Defines.Chain.CONTINUE
end)

script.on_internal_event(Defines.InternalEvents.ON_KEY_DOWN, function(key)
    -- The key 1 picks its choice; Enter does nothing there.
    if welcomeOpen == true and key == 49 then welcomeOpen = false end
    if key == 27 then
        if guessedSub ~= nil then guessedSub = nil else guessedScreen = nil end
    end
    return Defines.Chain.CONTINUE
end)

function apMenuSubScreen()
    local menu = Hyperspace.App.menu
    local screens = {
        function() return menu.shipBuilder.bOpen end,
        function() return menu.bScoreScreen end,
        function() return menu.bCreditScreen end,
        function() return menu.bSelectSave end,
        function() return menu.optionScreen.bOpen end,
        -- The welcome window of a new profile, and the question before a new game: Lua cannot see them, the
        -- module can.
        function() return _G.apNetMenuWindowOpen ~= nil and apNetMenuWindowOpen() end,
    }
    for _, read in ipairs(screens) do
        local ok, open = pcall(read)
        if ok and open == true then
            return true
        end
    end
    if homeShown() and welcomeGuessed() then return true end
    if guessedScreen ~= nil then
        if screensVisible() or not homeShown() then
            guessedScreen, guessedSub = nil, nil
        else
            return true
        end
    end
    return false
end

-- Mouse events carry window pixels, which only match the 1280x720 layout when the window is not scaled.
function apMousePosition(x, y)
    local ok, px, py = pcall(function()
        local position = Hyperspace.Mouse.position
        return position.x, position.y
    end)
    if ok and px ~= nil then
        return px, py
    end
    return x, y
end

function apPauseMenuOpen()
    local ok, open = pcall(function()
        return Hyperspace.App.gui.menu_pause
    end)
    return ok and open == true
end

function apTutorialRunning()
    local ok, active = pcall(function()
        return Hyperspace.Tutorial.bRunning
    end)
    return ok and active == true
end

function apModBanner()
    local connected = _G.apNetConnected and _G.apNetConnected()
    return apT(connected and "menu.banner.online" or "menu.banner.offline",
               { mod = MOD_NAME, version = MOD_VERSION })
end

local function describeSector()
    local starMap = Hyperspace.App.world.starMap
    if starMap == nil then
        return "sector=? (no star map)"
    end

    local sectorNumber = starMap.worldLevel + 1
    local sectorType = "?"
    local sectorName = "?"

    local sector = starMap.currentSector
    if sector ~= nil then
        local description = sector.description
        if description ~= nil then
            sectorType = tostring(description.type)
            sectorName = tostring(description.name:GetText())
        end
    end

    return string.format("sector=%d type=%s name=%s", sectorNumber, sectorType, sectorName)
end

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager.iShipId ~= 0 then
        return
    end
    apLog("JUMP_ARRIVE " .. describeSector())
end)
