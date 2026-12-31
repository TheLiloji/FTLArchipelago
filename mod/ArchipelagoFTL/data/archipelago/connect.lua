-- Set while FTL closes itself: nothing on the menu answers any more.
local quitting = nil

local TAG = "[AP-connect] "

local function connectLog(message)
    log(TAG .. message)
end

local ui = apUi

-- The panel is a window of the game: the light frame of its Options window around a dark well, the hangar's
-- labels, and the home screen's own word buttons (CONNECT like CONTINUE). WINDOW is its outside, glow included;
-- it hangs under the Archipelago logo (hud.lua), the well sits in it.
local WINDOW = { x = 12, w = 396 }
local HEADER = 38
local PAD = 12
-- The content stands further in than the well's own rim, so the slots around fields keep clear of it.
local INSET = 14
local ROW_H = 34
local LABEL_W = 100
local BUTTON_H = ui.MENU_BUTTON_H
local LINE_H = 16
local QUESTION = { x = 320, y = 190, w = 640, h = 250 }
local QUESTION_BUTTON_H = 26
-- The window explaining a missing network module, in the middle of the screen.
local MODULE_W = 700

local FIELDS = {
    { key = "uri", label = "connect.field.address", value = "archipelago.gg", max = 40 },
    { key = "port", label = "connect.field.port", value = "38281", max = 5, digitsOnly = true },
    { key = "slot", label = "connect.field.slot", value = "", max = 24 },
    { key = "password", label = "connect.field.password", value = "", max = 24, masked = true },
}

local DEFAULTS = {}
for index, field in ipairs(FIELDS) do DEFAULTS[index] = field.value end

local FOCUS_INITIAL = 3
local focus = FOCUS_INITIAL
local message = nil
local attempt = nil
local messageTone = "dim"
local shiftHeld = false
-- Caps Lock flips with each press (FTL runs on SDL2, which sends a key down per press). The module cannot tell
-- whether it was already on when FTL started, so that case still types lower case until it is pressed twice.
local capsLock = false
local ctrlHeld = false
-- Fields the last refusal blames, drawn in red until they are edited.
local blamed = {}
-- Editing: the cursor of the focused field (nil = at the end), Ctrl+A's selection of the whole field, and
-- Backspace held down, which repeats like in any text box.
local selectAll = false
local backspaceFrames = nil
-- True while the module hands over the text typed (see setCapture).
local capturing = false
local BACKSPACE_DELAY, BACKSPACE_EVERY = 24, 3

local function cursorOf(field)
    if field.cursor == nil or field.cursor > #field.value then
        return #field.value
    end
    return field.cursor
end

local function insertText(field, text)
    if selectAll then
        field.value, field.cursor, selectAll = "", 0, false
    end
    local at = cursorOf(field)
    text = text:sub(1, math.max(0, field.max - #field.value))
    field.value = field.value:sub(1, at) .. text .. field.value:sub(at + 1)
    field.cursor = at + #text
end

local function deleteBack(field)
    if selectAll then
        field.value, field.cursor, selectAll = "", 0, false
        return
    end
    local at = cursorOf(field)
    if at > 0 then
        field.value = field.value:sub(1, at - 1) .. field.value:sub(at + 1)
        field.cursor = at - 1
    end
end

local function deleteForward(field)
    if selectAll then
        field.value, field.cursor, selectAll = "", 0, false
        return
    end
    local at = cursorOf(field)
    field.value = field.value:sub(1, at) .. field.value:sub(at + 2)
    field.cursor = at
end

local function setFocus(index)
    focus = index
    selectAll = false
    backspaceFrames = nil
end

local onMenu = false

local AUTO_KEY = "ap_autoconnect"
-- The password typed before a seed change relaunches FTL, kept for that one relaunch only.
local RELAUNCH_PASSWORD_KEY = "relaunch_password"
-- The player picked that seed's save: the next launch connects to it, automatic connection or not.
local RELAUNCH_CONNECT_KEY = "ap_relaunch_connect"
local autoTried = false
local soloTried = false

local function autoActive()
    if _G.apNetRecall then
        return _G.apNetRecall(AUTO_KEY) == 1
    end
    local ok, value = pcall(function()
        return Hyperspace.metaVariables[AUTO_KEY]
    end)
    return ok and value == 1
end

local soloQuestion = false

-- With save profiles, solo plays in its own save: starting it from another save asks first.
local soloProfileQuestion = false

local function soloNeedsItsSave()
    if not (_G.apSavesSupported and apSavesSupported()) or apSavesCurrent() == "solo" then
        return false
    end
    soloProfileQuestion = true
    _G.apSoloPending = true
    connectLog("solo asked from another save: its own save is offered")
    return true
end

local function toggleSolo()
    if not _G.apSoloEnabled and soloNeedsItsSave() then
        return
    end
    if _G.apSoloEnabled then
        connectLog("solo mode stopped from the panel")
        if _G.apSoloStop then _G.apSoloStop() end
    elseif _G.apSoloSaved and _G.apSoloSaved() then
        soloQuestion = true
    else
        connectLog("solo mode started from the panel")
        if _G.apSoloStart then _G.apSoloStart() end
    end
end

local function continueSolo()
    soloQuestion = false
    connectLog("saved solo run resumed from the panel")
    if _G.apSoloResume then _G.apSoloResume() end
end

local function restartSolo()
    soloQuestion = false
    connectLog("solo run restarted from the panel")
    if _G.apSoloStart then _G.apSoloStart(true) end
end

local function seedActive()
    return _G.apContractState ~= nil and _G.apContractState.connected == true
end

local function leaveSeed()
    message, messageTone = nil, "dim"
    if _G.apSoloEnabled then
        toggleSolo()
        return
    end
    connectLog("disconnected from the panel")
    if _G.apNetDisconnect then pcall(_G.apNetDisconnect) end
    if _G.apContractUnload then apContractUnload() end
end

local function toggleAuto()
    local newValue = autoActive() and 0 or 1
    if _G.apNetRemember then
        _G.apNetRemember(AUTO_KEY, newValue)
    else
        pcall(function()
            Hyperspace.metaVariables[AUTO_KEY] = newValue
        end)
    end
    connectLog("automatic connection: " .. (newValue == 1 and "enabled" or "disabled"))
end

local resetAsked = false

local function profilesOn()
    return _G.apSavesSupported ~= nil and apSavesSupported()
end

local function resetQuestionText()
    if profilesOn() then
        return apT(_G.apSoloPending and "reset.question.profile.solo" or "reset.question.profile")
    end
    local reason = _G.apSeedChangeReason and _G.apSeedChangeReason() or "seedchange"
    if reason == "foreign" then
        return apT("reset.question.foreign")
    end
    return apT("reset.question.seedchange")
end

local function resetQuestionOpen()
    if soloProfileQuestion then
        return true
    end
    if resetAsked then
        return false
    end
    if _G.apNetProfileResetRequested and _G.apNetProfileResetRequested() then
        return false
    end
    return _G.apSeedChangeLeftovers ~= nil and _G.apSeedChangeLeftovers() == true
end

local function acceptReset()
    resetAsked = true
    soloProfileQuestion = false
    local solo = _G.apSoloPending
    _G.apSoloPending = false
    local autoBefore = autoActive()
    local done
    if profilesOn() then
        -- Its own save for this seed (or for solo): the current one stays as it is, swapped at the next launch.
        local fingerprint = _G.apSeedChangeFingerprint and apSeedChangeFingerprint() or nil
        done = apSavesSwitch(apSavesIdFor(fingerprint, solo, _G.apSeedChangeSlot and apSeedChangeSlot() or nil))
    else
        done = _G.apNetRequestProfileReset and _G.apNetRequestProfileReset()
        if done and _G.apNetForgetProgress then
            _G.apNetForgetProgress(_G.apSeedChangeFingerprint and apSeedChangeFingerprint() or nil)
        end
        if done and solo and _G.apSoloForgetProgress then _G.apSoloForgetProgress(true) end
    end
    if autoBefore and _G.apNetRemember then _G.apNetRemember(AUTO_KEY, 1) end
    if done and not solo and _G.apNetRemember then _G.apNetRemember(RELAUNCH_CONNECT_KEY, 1) end
    if _G.apSeedChangeAcknowledged then _G.apSeedChangeAcknowledged() end
    if done then
        local relaunch = _G.apNetRelaunchWhenClosed and _G.apNetRelaunchWhenClosed() or false
        if relaunch and FIELDS[4].value ~= "" and _G.apNetRememberText then
            _G.apNetRememberText(RELAUNCH_PASSWORD_KEY, FIELDS[4].value)
        end
        local closingKey = profilesOn() and (relaunch and "saves.relaunch" or "saves.restart")
            or (relaunch and "reset.relaunch" or "reset.asked")
        message, messageTone = apT(closingKey), "good"
        connectLog((profilesOn() and "save switched for the next launch" or "profile erased, dated copy kept alongside")
            .. (relaunch and ", automatic relaunch planned" or ", relaunch by hand"))
        apQuitSoon(message, relaunch)
    else
        message, messageTone = apT("reset.failed"), "warn"
        connectLog("reset failed: nothing was erased, progress is kept")
    end
end

local function declineReset()
    if soloProfileQuestion then
        soloProfileQuestion = false
        _G.apSoloPending = false
        message, messageTone = apT("reset.kept.profile"), "dim"
        return
    end
    -- With save profiles, keeping means this save stays with its own seed: the other seed is not taken in.
    if profilesOn() then
        _G.apSoloPending = false
        if _G.apSeedChangeAcknowledged then _G.apSeedChangeAcknowledged() end
        if _G.apNetDisconnect then pcall(_G.apNetDisconnect) end
        message, messageTone = apT("reset.kept.profile"), "dim"
        connectLog("the save keeps its own seed: the other seed is not loaded")
        return
    end
    if _G.apSeedChangeFingerprint and _G.apNetRememberSeed then
        local fingerprint = _G.apSeedChangeFingerprint()
        if fingerprint ~= nil then _G.apNetRememberSeed(fingerprint) end
    end
    if _G.apSeedChangeAcknowledged then _G.apSeedChangeAcknowledged() end
    message, messageTone = apT("reset.kept"), "dim"
    connectLog("the player keeps their progress despite the seed change")
    if _G.apSoloPending then
        _G.apSoloPending = false
        if _G.apSoloSaved and _G.apSoloSaved() then
            if _G.apSoloResume then _G.apSoloResume() end
        elseif _G.apSoloStart then
            _G.apSoloStart()
        end
    elseif FIELDS[3].value ~= "" then
        apConnectNow()
    end
end

-- The network module is missing (Hyperspace's own library in the FTL folder): nothing else can work, so a
-- window says it in the middle of the screen as soon as the home screen shows, with what to copy where. Once
-- closed, a red line in the panel opens it again. Demo mode needs no module.
local moduleShown = nil
-- The module could not even start a connection: the same cause, whatever the module says about itself.
local connectFailed = false

local function moduleMissing()
    local missing = connectFailed or (_G.apNetModuleMissing ~= nil and apNetModuleMissing() == true)
    return missing and _G.apSoloEnabled ~= true
end

-- Hyperspace.ftl was not patched into the game ("None" in ftlman): the library runs, but Hyperspace's own texts are
-- unknown to FTL. Multiverse hides it, it brings a hyperspace.xml of its own. Asked once, the texts never change.
local dataMissingSeen = nil

local function dataMissing()
    if dataMissingSeen == nil then
        local ok, text = pcall(function()
            return Hyperspace.Global.GetInstance():GetTextLibrary():GetText("confirm_report_crash")
        end)
        dataMissingSeen = ok and type(text) == "string" and text:find("^Could not find") ~= nil
    end
    return dataMissingSeen
end

-- Missing data first: clicking Apply again also puts Hyperspace's library back, so its steps cover both problems.
local INSTALL_PROBLEMS = {
    data = { title = "connect.no_data.title", why = "home.data.why", again = "home.data.again",
             steps = { "home.module.step1", "home.data.step2", "home.module.step2", "home.module.step3",
                       "home.module.step4" } },
    module = { title = "connect.no_module.title", why = "home.module.why", again = "home.module.again",
               steps = { "home.module.step1", "home.module.step2", "home.module.step3", "home.module.step4" },
               demo = "home.module.demo" },
}

local function installProblem()
    if dataMissing() then return INSTALL_PROBLEMS.data end
    if moduleMissing() then return INSTALL_PROBLEMS.module end
    return nil
end

-- The red line of the panel. With the module there, connecting works: its messages are not hidden by the line.
local function problemLine()
    local problem = installProblem()
    if problem ~= nil and message ~= nil and not moduleMissing() then return nil end
    return problem
end

local function moduleWindowOpen()
    if moduleShown == nil then moduleShown = installProblem() ~= nil end
    return moduleShown and installProblem() ~= nil
end

local function currentQuestion()
    if soloQuestion then
        local saved = _G.apSoloSaved and _G.apSoloSaved() or { done = 0, total = 0 }
        return { title = apT("question.solo.title"), text = apT("solo.question", saved),
                 yes = "solo.continue", yesTone = "good", accept = continueSolo,
                 no = "solo.restart", noTone = "warn", decline = restartSolo }
    end
    if resetQuestionOpen() then
        -- Starting solo from another save is not a seed change: the title says what is asked.
        return { title = apT(soloProfileQuestion and "question.solo_save.title" or "question.seed.title"),
                 text = resetQuestionText(),
                 yes = profilesOn() and "reset.yes.profile" or "reset.yes",
                 yesTone = profilesOn() and "good" or "warn", accept = acceptReset,
                 no = "reset.no", noTone = "dim", decline = declineReset }
    end
    return nil
end

-- A window of the home screen is open (the seed question, the Saves menu): the title and messages step aside.
function apConnectQuestionOpen()
    return currentQuestion() ~= nil or moduleWindowOpen() or (_G.apSavesIsOpen ~= nil and apSavesIsOpen())
end

local function hangarOpen()
    local ok, closed = pcall(function()
        return Hyperspace.App.menu.bOpen ~= true
    end)
    if ok and closed then
        return true
    end
    local open = _G.apMenuSubScreen and _G.apMenuSubScreen()
    return open == true
end

local function home()
    local top = _G.apHomeStackTop and apHomeStackTop() or 150
    return top, _G.apHomeFolded ~= nil and apHomeFolded()
end

-- The lines under the buttons: the last message, or the keys. A broken install is one red line instead.
local function messageLines(width)
    local lines = {}
    local problem = problemLine()
    if problem ~= nil then
        lines[1] = { apT(problem.title), "bad", 12 }
        lines[2] = { apT(problem.again), "dim" }
        return lines
    end
    if message ~= nil then
        for _, line in ipairs(ui.lines(9, message, width, 20)) do lines[#lines + 1] = { line, messageTone } end
    end
    if message == nil or #lines <= 2 then
        for _, line in ipairs(ui.lines(9, apT("connect.keys"), width, 20)) do lines[#lines + 1] = { line, "dim" } end
    end
    return lines
end

-- The small print of the status window. Multiverse redraws font 9 much smaller than the base game's (letters about
-- 4 px wide instead of 6): there, font 10, the size of the base game's font 9, keeps it readable.
local function smallFont()
    if _G.apGameName == "FTL Multiverse" then
        return 10, 16
    end
    return 9, 15
end

-- The seed's state and its goal, in the window that replaces the form once connected: each line with its font,
-- its tone and the height it takes. Kind "meter" draws a gauge.
local function statusRows(w)
    local rows = {}
    local small, smallH = smallFont()
    local goal = _G.apGoalText and apGoalText() or nil
    if goal ~= nil then
        rows[#rows + 1] = { kind = "gap", h = 10 }
        local headline = goal.reached and goal.headline or goal.statement
        -- The window's heading, in the game's heading size: font 18 filled the panel with a short English goal.
        local font = ui.fittingFont({ 12, 10 }, w, headline)
        rows[#rows + 1] = { text = headline, font = font, tone = goal.reached and "good" or "game_light",
                            h = font == 18 and 28 or 22 }
        rows[#rows + 1] = { kind = "meter", label = apT("home.goal.victories"), done = goal.done, total = goal.total,
                            h = 18 }
        if goal.archives ~= nil then
            rows[#rows + 1] = { kind = "meter", label = apT("home.goal.archives"), done = goal.archives.done,
                                total = goal.archives.total, h = 18 }
        end
        for _, line in ipairs(goal.lines) do
            for _, piece in ipairs(ui.lines(small, line.text, w, 2)) do
                rows[#rows + 1] = { text = piece, font = small, tone = line.tone, h = smallH }
            end
        end
        if goal.archives ~= nil and goal.archives.done < goal.archives.total then
            for _, piece in ipairs(ui.lines(small, apT("home.goal.archives.what"), w, 2)) do
                rows[#rows + 1] = { text = piece, font = small, tone = "dim", h = smallH }
            end
        end
    end
    if _G.apAdvancedEditionOff and apAdvancedEditionOff() then
        for _, piece in ipairs(ui.lines(small, apT("hud.advanced_off"), w, 2)) do
            rows[#rows + 1] = { text = piece, font = small, tone = "warn", h = smallH }
        end
    end
    local mismatch = _G.apVersionMismatchText and apVersionMismatchText() or nil
    if mismatch ~= nil then
        for _, piece in ipairs(ui.lines(small, mismatch, w, 4)) do
            rows[#rows + 1] = { text = piece, font = small, tone = "warn", h = smallH }
        end
    end
    if _G.apSeedSummaryParts then
        rows[#rows + 1] = { kind = "gap", h = 6 }
        -- Whole parts on each line: a long translation goes on to a second line instead of being cut.
        local line = nil
        for _, part in ipairs(apSeedSummaryParts()) do
            local joined = line and (line .. "   " .. part) or part
            if line ~= nil and ui.width(small, ui.glyphs(small, joined)) > w then
                rows[#rows + 1] = { text = line, font = small, tone = "dim", h = smallH }
                joined = part
            end
            line = joined
        end
        if line ~= nil then rows[#rows + 1] = { text = line, font = small, tone = "dim", h = smallH } end
    end
    return rows
end

local function geometry()
    local top = home()
    local wellX, wellW = WINDOW.x + ui.GAME_RIM, WINDOW.w - ui.GAME_RIM * 2
    local x, w = wellX + INSET, wellW - INSET * 2
    local lines = messageLines(w)
    local textH = 0
    for _, line in ipairs(lines) do textH = textH + LINE_H + (line[3] and 4 or 0) end
    -- The home screen's own word buttons, CONNECT first like CONTINUE: one row when every word fits whole,
    -- else CONNECT and DEMO MODE on the first and SAVES under them (long translations).
    local first = { apT(attempt ~= nil and "connect.button.busy" or "connect.button"), apT("connect.solo") }
    local words = { first[1] }
    if profilesOn() then words[#words + 1] = apT("saves.button") end
    words[#words + 1] = first[2]
    local twoRows = #words > 2 and not ui.menuRowFits(words, w)
    local rowsH = BUTTON_H + (twoRows and BUTTON_H + 6 or 0)
    local wellH = PAD + #FIELDS * ROW_H + ROW_H + rowsH + 10 + textH + PAD
    local height = HEADER + wellH + ui.GAME_RIM
    local g = { window = { x = WINDOW.x, y = top, w = WINDOW.w, h = height }, fields = {}, lines = lines }
    g.panel = g.window
    g.well = { x = wellX, y = top + HEADER, w = wellW, h = wellH }
    local y = g.well.y + PAD + 4
    for index = 1, #FIELDS do
        g.fields[index] = { x = x + LABEL_W, y = y, w = w - LABEL_W, h = 22 }
        y = y + ROW_H
    end
    g.auto = { x = x, y = y + 3, w = w, h = 16 }
    y = y + ROW_H - 2
    local areas
    if twoRows then
        g.buttonFont, areas = ui.menuRow(first, x, y, w, BUTTON_H)
        g.button, g.solo = areas[1], areas[2]
        local _, under = ui.menuRow({ apT("saves.button") }, x, y + BUTTON_H + 6, w, BUTTON_H)
        g.saves = under[1]
    else
        g.buttonFont, areas = ui.menuRow(words, x, y, w, BUTTON_H)
        g.button, g.solo = areas[1], areas[#areas]
        g.saves = profilesOn() and areas[2] or { x = -100, y = -100, w = 0, h = 0 }
    end
    g.message = { x = x, y = y + rowsH + 10, w = w, h = textH }

    local rows = statusRows(w)
    local linesH = 0
    for _, row in ipairs(rows) do linesH = linesH + row.h end
    local leaveWords = { apT(_G.apSoloEnabled and "connect.solo.stop" or "connect.disconnect") }
    if profilesOn() then leaveWords[2] = apT("saves.button") end
    -- Both words on one line when they fit whole, in the smaller button font if need be (French under Multiverse,
    -- whose button font is wider), else one under the other with a little more room above the frame.
    local leaveFont = nil
    if #leaveWords > 1 and not ui.menuRowFits(leaveWords, w) and ui.menuRowFits(leaveWords, w, ui.FONT_BUTTON_SMALL) then
        leaveFont = ui.FONT_BUTTON_SMALL
    end
    local stacked = #leaveWords > 1 and leaveFont == nil and not ui.menuRowFits(leaveWords, w)
    local leaveH = BUTTON_H + (stacked and BUTTON_H + 10 or 0)
    local statusWellH = PAD + 18 + 10 + linesH + 12 + leaveH + PAD - 2
    local statusH = HEADER + statusWellH + ui.GAME_RIM
    g.status = { x = WINDOW.x, y = top, w = WINDOW.w, h = statusH }
    g.statusWell = ui.gameWellOf(g.status, HEADER)
    g.rows = rows
    local buttonsY = g.statusWell.y + g.statusWell.h - PAD - leaveH + 2
    if stacked then
        g.statusFont, areas = ui.menuRow({ leaveWords[1] }, x, buttonsY, w, BUTTON_H)
        g.leave = areas[1]
        local _, under = ui.menuRow({ leaveWords[2] }, x, buttonsY + BUTTON_H + 6, w, BUTTON_H)
        g.savesStatus = under[1]
    else
        g.statusFont, areas = ui.menuRow(leaveWords, x, buttonsY, w, BUTTON_H, leaveFont)
        g.leave = areas[1]
        g.savesStatus = areas[2] or { x = -100, y = -100, w = 0, h = 0 }
    end

    g.question = QUESTION
    local buttonsTop = QUESTION.y + QUESTION.h - ui.GAME_RIM - PAD - QUESTION_BUTTON_H
    local buttonWidth = math.floor((QUESTION.w - ui.GAME_RIM * 2 - PAD * 2 - 18) / 2)
    g.resetYes = { x = QUESTION.x + ui.GAME_RIM + PAD, y = buttonsTop, w = buttonWidth, h = QUESTION_BUTTON_H }
    g.resetNo = { x = QUESTION.x + ui.GAME_RIM + PAD + buttonWidth + 18, y = buttonsTop, w = buttonWidth,
                  h = QUESTION_BUTTON_H }
    -- A word too long for half the window (German "EIGENEN SPIELSTAND NUTZEN"): one button over the other, each the
    -- whole width, so the word stays inside its button.
    local asked = currentQuestion()
    if asked ~= nil then
        local widest = math.max(ui.width(ui.FONT_BUTTON, ui.upper(apT(asked.yes))),
            ui.width(ui.FONT_BUTTON, ui.upper(apT(asked.no))))
        if widest > buttonWidth - 16 then
            local full = buttonWidth * 2 + 18
            g.resetYes = { x = g.resetYes.x, y = buttonsTop - QUESTION_BUTTON_H - 8, w = full, h = QUESTION_BUTTON_H }
            g.resetNo = { x = g.resetYes.x, y = buttonsTop, w = full, h = QUESTION_BUTTON_H }
        end
    end

    -- The window of a broken install: its steps, then its buttons, centred on the screen.
    local problem = installProblem() or INSTALL_PROBLEMS.module
    local mw = MODULE_W - ui.GAME_RIM * 2 - PAD * 2 - 8
    local steps = {}
    steps[#steps + 1] = { apT(problem.why), "text" }
    for _, key in ipairs(problem.steps) do
        steps[#steps + 1] = { apT(key), "text" }
    end
    if problem.demo then steps[#steps + 1] = { apT(problem.demo), "dim" } end
    local stepLines, stepsH = {}, 0
    for index, step in ipairs(steps) do
        local numbered = index > 1 and index <= #problem.steps + 1
        for part, piece in ipairs(ui.lines(10, step[1], mw - (numbered and 18 or 0), 6)) do
            stepLines[#stepLines + 1] = { text = piece, tone = step[2], indent = numbered,
                                          number = numbered and part == 1 and (index - 1) or nil }
            stepsH = stepsH + 18
        end
        stepsH = stepsH + 8
        stepLines[#stepLines].after = 8
    end
    local moduleH = HEADER + PAD + 6 + stepsH + 8 + QUESTION_BUTTON_H + PAD + ui.GAME_RIM
    local mx, my = math.floor((1280 - MODULE_W) / 2), math.floor((720 - moduleH) / 2)
    g.module = { x = mx, y = my, w = MODULE_W, h = moduleH, lines = stepLines }
    local mbW = 220
    local mbY = my + moduleH - ui.GAME_RIM - PAD - QUESTION_BUTTON_H
    g.moduleOk = { x = mx + MODULE_W - ui.GAME_RIM - PAD - mbW, y = mbY, w = mbW, h = QUESTION_BUTTON_H }
    if problem.demo then
        g.moduleDemo = { x = mx + ui.GAME_RIM + PAD, y = mbY, w = mbW, h = QUESTION_BUTTON_H }
    end
    return g
end

local function inside(box, x, y)
    return x >= box.x and x <= box.x + box.w
        and y >= box.y and y <= box.y + box.h
end

local function displayValue(field)
    if field.masked then
        return string.rep("*", #field.value)
    end
    return field.value
end

local function header(box, value)
    ui.gameHeader(box, value)
end

local function drawQuestion(question)
    local g = geometry()
    local q = g.question
    ui.shade()
    ui.gameWindow(q.x, q.y, q.w, q.h)
    header(q, question.title)
    local well = ui.gameWellOf(q, HEADER)
    ui.gameWell(well.x, well.y, well.w, well.h)
    ui.wrapped(10, well.x + PAD + 4, well.y + PAD + 4, well.w - PAD * 2 - 8, "text", question.text)
    ui.gameSlot(g.resetYes)
    ui.gameButton("connect.question.yes", g.resetYes, apT(question.yes), false)
    ui.gameSlot(g.resetNo)
    ui.gameButton("connect.question.no", g.resetNo, apT(question.no), false)
end

local function drawModule()
    local g = geometry()
    local m = g.module
    ui.shade()
    ui.gameWindow(m.x, m.y, m.w, m.h)
    header(m, apT((installProblem() or INSTALL_PROBLEMS.module).title))
    local well = ui.gameWellOf(m, HEADER)
    ui.gameWell(well.x, well.y, well.w, well.h)
    local x, y = well.x + PAD + 4, well.y + PAD + 6
    for _, line in ipairs(m.lines) do
        if line.number then
            ui.text(10, x, y, 16, "game_yellow", tostring(line.number) .. ".")
        end
        ui.text(10, x + (line.indent and 18 or 0), y, well.w - PAD * 2 - 8 - (line.indent and 18 or 0), line.tone,
            line.text)
        y = y + 18 + (line.after or 0)
    end
    if g.moduleDemo then
        ui.gameSlot(g.moduleDemo)
        ui.gameButton("connect.module.demo", g.moduleDemo, apT("connect.solo"), false)
    end
    ui.gameSlot(g.moduleOk)
    ui.gameButton("connect.module.ok", g.moduleOk, apT("home.module.ok"), false)
end

local function drawField(index, field, box)
    local focused = index == focus
    local wrong = blamed[index] == true
    ui.text(9, box.x - LABEL_W, box.y + 4, LABEL_W - 8, wrong and "bad" or (focused and "game_yellow" or "dim"),
        apT(field.label))
    ui.gameSlot(box)
    if focused or wrong then
        ui.outline(box.x - 3, box.y - 3, box.w + 6, box.h + 6, wrong and "bad" or "game_light", 1)
    end
    local value = displayValue(field)
    if focused and selectAll and value ~= "" then
        ui.rect(box.x + 4, box.y + 3, math.min(box.w - 8, ui.width(10, value) + 4), box.h - 6, "accent")
    end
    ui.text(10, box.x + 6, box.y + 5, box.w - 12, focused and "title" or "text", value)
    if focused and not selectAll then
        local caret = ui.width(10, value:sub(1, cursorOf(field)))
        ui.rect(box.x + 6 + math.min(caret, box.w - 14), box.y + 4, 1, box.h - 8, "title")
    end
end

local function drawForm()
    local g = geometry()
    local win, well = g.window, g.well
    ui.gameWindow(win.x, win.y, win.w, win.h)
    header(win, apT("connect.title"))
    ui.gameWell(well.x, well.y, well.w, well.h)
    _G.apHomeStackBottom = win.y + win.h

    for index, field in ipairs(FIELDS) do
        drawField(index, field, g.fields[index])
    end

    ui.gameCheckbox(g.auto.x, g.auto.y, autoActive(), apT("connect.auto"), g.auto.w, ui.hovered(g.auto))
    ui.menuButton(g.button, apT(attempt ~= nil and "connect.button.busy" or "connect.button"), attempt ~= nil, nil,
        g.buttonFont)
    if profilesOn() then
        ui.menuButton(g.saves, apT("saves.button"), false, nil, g.buttonFont)
    end
    ui.menuButton(g.solo, apT("connect.solo"), false, nil, g.buttonFont)

    local y = g.message.y
    for _, line in ipairs(g.lines) do
        ui.text(line[3] or 9, g.message.x, y, g.message.w, line[2], line[1])
        y = y + LINE_H + (line[3] and 4 or 0)
    end
end

local function drawStatus()
    local g = geometry()
    local s, well = g.status, g.statusWell
    local solo = _G.apSoloEnabled == true
    local online = _G.apNetConnected and apNetConnected()
    ui.gameWindow(s.x, s.y, s.w, s.h)
    _G.apHomeStackBottom = s.y + s.h

    -- The title band says who is playing; a coloured mark in the well repeats the state.
    local status
    if solo then
        status = apT("dash.status.solo")
    elseif online then
        status = apT("dash.status.online", { slot = tostring(_G.apOwnSlotName and apOwnSlotName() or "?") })
    else
        status = apT("dash.status.offline")
    end
    header(s, status)
    ui.gameWell(well.x, well.y, well.w, well.h)

    local x, w = well.x + INSET, well.w - INSET * 2
    local y = well.y + PAD
    local counts = _G.apCheckCount and apCheckCount() or { sent = 0, total = 0 }
    ui.rect(x, y + 3, 8, 8, (solo or online) and "good" or "warn")
    ui.text(10, x + 14, y, w - 80, "text", apT("dash.checks.title"))
    if counts.total > 0 then
        ui.textRight(10, x + w, y, 140, "text", apT("dash.checks.count", { done = counts.sent, total = counts.total }))
        ui.bar(x, y + 18, w, 5, counts.sent / counts.total, counts.sent >= counts.total and "good" or "game_light")
    end
    y = y + 28
    for _, row in ipairs(g.rows) do
        if row.kind == "meter" then
            local count = apT("dash.fraction", { done = row.done, total = row.total })
            -- Every gauge ends at the same place, whatever its count.
            local small = smallFont()
            local countW = math.max(ui.width(small, count), ui.width(small, apT("dash.fraction", { done = 88, total = 88 })))
            local labelW = math.min(130, math.floor(w * 0.4))
            ui.text(small, x, y + 1, labelW, "dim", row.label)
            local full = row.total > 0 and row.done >= row.total
            ui.textRight(small, x + w, y + 1, countW, full and "good" or "text", count)
            local barX, barW = x + labelW + 8, w - labelW - countW - 18
            -- Few to get: one pip each, like the game's power bars; many: a gauge.
            if row.total > 0 and row.total <= 12 then
                local gap = 3
                local pipW = math.floor((barW - gap * (row.total - 1)) / row.total)
                for pip = 1, row.total do
                    ui.rect(barX + (pip - 1) * (pipW + gap), y + 4, pipW, 8,
                        pip <= row.done and (full and "good" or "game_light") or "faint")
                end
            else
                ui.bar(barX, y + 6, barW, 5, row.total > 0 and row.done / row.total or 0, full and "good" or "game_light")
            end
        elseif row.text then
            ui.text(row.font, x, y, w, row.tone, row.text)
        end
        y = y + row.h
    end
    ui.menuButton(g.leave, apT(solo and "connect.solo.stop" or "connect.disconnect"), false, nil, g.statusFont)
    if profilesOn() then
        ui.menuButton(g.savesStatus, apT("saves.button"), false, nil, g.statusFont)
    end
end

local function resumeLast()
    local kept = _G.apNetRecallText and _G.apNetRecallText(RELAUNCH_PASSWORD_KEY) or ""
    if kept ~= "" then
        FIELDS[4].value = kept
        _G.apNetRememberText(RELAUNCH_PASSWORD_KEY, "")
    end
    if _G.apNetLastConnection == nil then
        return
    end
    local ok, last = pcall(_G.apNetLastConnection)
    if not ok or last == nil then
        return
    end
    local uri = tostring(last.uri):gsub("^wss?://", "")
    local address, port = uri:match("^(.*):(%d+)$")
    if address == nil then
        address, port = uri, nil
    end
    if address ~= "" then FIELDS[1].value = address end
    if port then FIELDS[2].value = port end
    if last.slot then
        FIELDS[3].value = last.slot
        focus = 4
    end
    local place = _G.apSavesLastPlace and apSavesLastPlace() or nil
    if place ~= nil then
        FIELDS[3].value = place.slot
        focus = 4
        if place.uri ~= "" then FIELDS[1].value = place.uri end
        if place.port ~= "" then FIELDS[2].value = place.port end
    end
end

local connectedMessage = nil
local shownRefusal = nil

local function followAttempt()
    local contract = _G.apContractState
    -- A reconnection happens without a click: its outcome must replace a "connected" left from before.
    if attempt == nil then
        local refusal = contract ~= nil and contract.refusal or nil
        -- Shown once when it appears, so the answers to the question that follows are not written over.
        if refusal ~= nil and refusal ~= shownRefusal then
            message, messageTone = apT("contract.refused", { reason = refusal }), "warn"
        elseif connectedMessage ~= nil and message == connectedMessage
            and not (_G.apNetConnected and _G.apNetConnected()) then
            message, messageTone, connectedMessage = nil, "dim", nil
        end
        shownRefusal = refusal
        return
    end
    if contract ~= nil and contract.refusal ~= nil then
        message, messageTone = apT("contract.refused", { reason = contract.refusal }), "warn"
        shownRefusal = contract.refusal
        attempt = nil
    elseif _G.apNetConnected and _G.apNetConnected() and contract ~= nil and contract.connected then
        message, messageTone = apT("net.connected", { slot = attempt.slot }), "good"
        connectedMessage = message
        attempt = nil
    elseif _G.apNetState ~= nil and _G.apNetState.refusal ~= nil then
        message, messageTone = _G.apNetState.refusal, "warn"
        local reasons = tostring(_G.apNetState.refusalReasons or "")
        blamed = { [3] = reasons:find("InvalidSlot", 1, true) ~= nil or nil,
                   [4] = reasons:find("InvalidPassword", 1, true) ~= nil or nil }
        attempt = nil
    elseif _G.apNetState ~= nil and _G.apNetState.unreachableShown then
        message, messageTone = apT("net.error.unreachable"), "warn"
        blamed = { [1] = true, [2] = true }
        attempt = nil
    end
end

function apConnectResetAutoForTesting()
    autoTried = false
    onMenu = false
end

function apConnectNow()
    local values = {}
    for _, field in ipairs(FIELDS) do values[field.key] = field.value end
    -- Slot names can hold spaces, but not at either end: a stray one would only make the server refuse.
    values.uri = values.uri:match("^%s*(.-)%s*$"):gsub("/+$", "")
    values.slot = values.slot:match("^%s*(.-)%s*$")

    if values.slot == "" then
        message, messageTone = apT("connect.need_slot"), "warn"
        return false
    end

    -- The room page shows "archipelago.gg:54321": pasted whole into the address, its port wins over the field.
    local address = values.uri
    if values.port ~= "" and not address:match(":%d+$") then
        address = address .. ":" .. values.port
    end
    -- A local server has no TLS: without a scheme the secure attempt fails first, slowly enough on some
    -- machines to warn "not answering" before the plain one connects.
    local target = address
    local host = address:lower():match("^([^:/]+)") or ""
    if not address:find("://", 1, true) and (host == "localhost" or host == "127.0.0.1") then
        target = "ws://" .. address
    end

    connectLog("attempting to " .. address .. ", slot " .. values.slot)
    blamed = {}
    if _G.apContractState then
        _G.apContractState.refusal = nil
    end

    local ok = false
    if _G.apNetConnect then
        local succeeded, result = pcall(_G.apNetConnect, target, values.slot, values.password)
        ok = succeeded and result ~= false
    end

    if ok then
        message, messageTone = apT("connect.trying", { uri = address }), "good"
        attempt = { slot = values.slot }
    else
        attempt = nil
        message, messageTone = nil, "dim"
        connectFailed, moduleShown = true, true
    end
    return ok
end

function apConnectResetForTesting()
    attempt = nil
    for index, field in ipairs(FIELDS) do
        field.value = DEFAULTS[index]
    end
    focus, message, messageTone, shiftHeld, ctrlHeld, blamed = FOCUS_INITIAL, nil, "dim", false, false, {}
    capsLock = false
    selectAll, backspaceFrames, capturing = false, nil, false
    for _, field in ipairs(FIELDS) do field.cursor = nil end
    onMenu = false
    autoTried = false
    soloTried = false
    soloQuestion = false
    resetAsked = false
    moduleShown, connectFailed, dataMissingSeen = nil, false, nil
end

function apConnectAreaForTesting(name)
    return geometry()[name]
end

function apConnectState()
    local state = { focus = focus, message = message, onMenu = onMenu }
    for _, field in ipairs(FIELDS) do state[field.key] = field.value end
    return state
end

local WITH_SHIFT = {
    [Defines.SDL.KEY_SPACE] = " ",
    [Defines.SDL.KEY_SEMICOLON] = ":",
    [Defines.SDL.KEY_MINUS] = "_",
    [Defines.SDL.KEY_SLASH] = "?",
    [Defines.SDL.KEY_PERIOD] = ">",
}
local WITHOUT_SHIFT = {
    [Defines.SDL.KEY_SPACE] = " ",
    [Defines.SDL.KEY_COLON] = ":",
    [Defines.SDL.KEY_KP_PERIOD] = ".",
    [Defines.SDL.KEY_KP_MINUS] = "-",
    [Defines.SDL.KEY_PERIOD] = ".",
    [Defines.SDL.KEY_MINUS] = "-",
    [Defines.SDL.KEY_SLASH] = "/",
    [Defines.SDL.KEY_SEMICOLON] = ";",
}

local function character(key)
    if key >= Defines.SDL.KEY_a and key <= Defines.SDL.KEY_z then
        local letter = string.char(key)
        -- Caps Lock with Shift types lower case, like any text box.
        return (shiftHeld ~= capsLock) and letter:upper() or letter
    end
    if key >= Defines.SDL.KEY_0 and key <= Defines.SDL.KEY_9 then
        return string.char(key)
    end
    if key >= Defines.SDL.KEY_KP0 and key <= Defines.SDL.KEY_KP9 then
        return tostring(key - Defines.SDL.KEY_KP0)
    end
    local keyMap = shiftHeld and WITH_SHIFT or WITHOUT_SHIFT
    return keyMap[key]
end

-- The panel reads what the module saw typed, with the player's keyboard layout (an AZERTY "1" has the key code
-- of "&"). Only plain ASCII goes in: the cursor and Backspace count bytes. An older module has no capture and
-- the keys are read as before.
local function setCapture(want)
    if want ~= capturing then
        capturing = want and apNetCaptureText("connect", true) or false
        if not want then apNetCaptureText("connect", false) end
    end
end

local function takeTyped()
    if not capturing then return end
    local typed = apNetTakeText():gsub("[^\32-\126]", "")
    if typed == "" then return end
    local field = FIELDS[focus]
    if field.digitsOnly then typed = typed:gsub("%D", "") end
    if typed ~= "" then
        insertText(field, typed)
        blamed[focus] = nil
    end
end

-- Ctrl+V puts the clipboard in the field. An address copied with its port, or the room page's whole
-- "/connect archipelago.gg:54321", fills both fields.
local function paste()
    local text = (_G.apNetClipboard and apNetClipboard() or ""):match("^%s*(.-)%s*$")
    text = text:gsub("^/connect%s+", "")
    local empty = apT(_G.apNetPlatform and apNetPlatform() == "linux" and "connect.paste_empty.linux"
        or "connect.paste_empty")
    if text == "" then
        message, messageTone = empty, "warn"
        return
    end
    if message == apT("connect.paste_empty") or message == apT("connect.paste_empty.linux") then
        message, messageTone = nil, "dim"
    end
    local field = FIELDS[focus]
    if field.key == "uri" or field.key == "port" then
        local bare = text:gsub("^wss?://", ""):gsub("/+$", "")
        -- Whatever follows the port (a path, a password, a sentence) stays out of both fields.
        local host, port = bare:match("^([^%s:/]+):(%d+)")
        if host ~= nil then
            FIELDS[1].value, FIELDS[2].value = host:sub(1, FIELDS[1].max), port:sub(1, FIELDS[2].max)
            blamed[1], blamed[2] = nil, nil
            return
        end
        if field.key == "uri" then text = bare end
    end
    if field.digitsOnly then text = text:gsub("%D", "") end
    -- At the cursor, like any text box; with Ctrl+A first, in place of the whole field.
    insertText(field, text)
    blamed[focus] = nil
end

script.on_internal_event(Defines.InternalEvents.ON_KEY_UP, function(key)
    if key == Defines.SDL.KEY_LSHIFT or key == Defines.SDL.KEY_RSHIFT then
        shiftHeld = false
    end
    if key == Defines.SDL.KEY_LCTRL or key == Defines.SDL.KEY_RCTRL then
        ctrlHeld = false
    end
    if key == Defines.SDL.KEY_BACKSPACE then
        backspaceFrames = nil
    end
    return Defines.Chain.CONTINUE
end)

script.on_internal_event(Defines.InternalEvents.ON_KEY_DOWN, function(key)
    -- Followed everywhere, so a press during a run still counts once back on the menu.
    if key == Defines.SDL.KEY_CAPSLOCK then
        capsLock = not capsLock
    end
    if quitting then
        return Defines.Chain.PREEMPT
    end
    -- A question stands until it is answered: nothing behind it answers.
    if onMenu and (currentQuestion() ~= nil or moduleWindowOpen()) then
        if moduleWindowOpen() and (key == Defines.SDL.KEY_RETURN or key == Defines.SDL.KEY_KP_ENTER
            or key == Defines.SDL.KEY_ESCAPE) then
            moduleShown = false
        end
        return Defines.Chain.PREEMPT
    end
    if onMenu and key == Defines.SDL.KEY_ESCAPE and _G.apSavesIsOpen and apSavesIsOpen() then
        apSavesEscape()
        return Defines.Chain.PREEMPT
    end
    if not onMenu or seedActive() or (_G.apHomeFolded and apHomeFolded()) then
        return Defines.Chain.CONTINUE
    end
    -- Text typed before this key (same frame) goes in first, in the field it was typed in.
    takeTyped()
    if key == Defines.SDL.KEY_LSHIFT or key == Defines.SDL.KEY_RSHIFT then
        shiftHeld = true
        return Defines.Chain.CONTINUE
    end
    if key == Defines.SDL.KEY_LCTRL or key == Defines.SDL.KEY_RCTRL then
        ctrlHeld = true
        return Defines.Chain.CONTINUE
    end
    if ctrlHeld and key == Defines.SDL.KEY_v then
        paste()
        return Defines.Chain.PREEMPT
    end
    if ctrlHeld and key == Defines.SDL.KEY_a then
        selectAll = true
        return Defines.Chain.PREEMPT
    end

    if key == Defines.SDL.KEY_TAB or key == Defines.SDL.KEY_DOWN then
        setFocus(focus % #FIELDS + 1)
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_UP then
        setFocus((focus - 2) % #FIELDS + 1)
        return Defines.Chain.PREEMPT
    end
    local field = FIELDS[focus]
    if key == Defines.SDL.KEY_LEFT or key == Defines.SDL.KEY_RIGHT then
        local at = selectAll and (key == Defines.SDL.KEY_LEFT and 0 or #field.value) or cursorOf(field)
        if not selectAll then
            at = at + (key == Defines.SDL.KEY_LEFT and -1 or 1)
        end
        field.cursor = math.max(0, math.min(#field.value, at))
        selectAll = false
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_HOME or key == Defines.SDL.KEY_END then
        field.cursor = key == Defines.SDL.KEY_HOME and 0 or #field.value
        selectAll = false
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_DELETE then
        blamed[focus] = nil
        deleteForward(field)
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_RETURN or key == Defines.SDL.KEY_KP_ENTER then
        apConnectNow()
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_BACKSPACE then
        blamed[focus] = nil
        deleteBack(field)
        backspaceFrames = 0
        return Defines.Chain.PREEMPT
    end

    local c = character(key)
    if c ~= nil and capturing then
        -- The module gives the character itself, before the next drawing.
        return Defines.Chain.PREEMPT
    end
    if c ~= nil then
        -- On a French keyboard the dot is Shift and the ";" key, which reads as ":" here. An address has no
        -- use for a colon (the port has its own field), so there it is a dot.
        if field.key == "uri" and c == ":" and key == Defines.SDL.KEY_SEMICOLON then
            c = "."
        end
        if field.digitsOnly and not c:match("%d") then
            return Defines.Chain.PREEMPT
        end
        insertText(field, c)
        blamed[focus] = nil
        return Defines.Chain.PREEMPT
    end
    return Defines.Chain.CONTINUE
end)

script.on_internal_event(Defines.InternalEvents.ON_MOUSE_L_BUTTON_DOWN, function(x, y)
    if quitting then
        return Defines.Chain.PREEMPT
    end
    if not onMenu then
        return Defines.Chain.CONTINUE
    end
    x, y = apMousePosition(x, y)
    if _G.apSavesClick and apSavesClick(x, y) then
        return Defines.Chain.PREEMPT
    end
    local g = geometry()
    if moduleWindowOpen() then
        if inside(g.moduleOk, x, y) then
            moduleShown = false
        elseif g.moduleDemo and inside(g.moduleDemo, x, y) then
            moduleShown = false
            toggleSolo()
        end
        return Defines.Chain.PREEMPT
    end
    local question = currentQuestion()
    if question == nil and _G.apHomeTitleArea and inside(apHomeTitleArea(), x, y) then
        apHomeToggleFold()
        return Defines.Chain.PREEMPT
    end
    if question == nil and _G.apHomeFolded and apHomeFolded() then
        return Defines.Chain.CONTINUE
    end
    if question ~= nil then
        if inside(g.resetYes, x, y) then
            question.accept()
            return Defines.Chain.PREEMPT
        end
        if inside(g.resetNo, x, y) then
            question.decline()
            return Defines.Chain.PREEMPT
        end
        return Defines.Chain.PREEMPT
    end
    if question == nil and profilesOn() and inside(seedActive() and g.savesStatus or g.saves, x, y) then
        apSavesOpen()
        return Defines.Chain.PREEMPT
    end
    if seedActive() then
        if inside(g.leave, x, y) then
            leaveSeed()
            return Defines.Chain.PREEMPT
        end
        return Defines.Chain.CONTINUE
    end
    for index, box in ipairs(g.fields) do
        if inside(box, x, y) then
            setFocus(index)
            return Defines.Chain.PREEMPT
        end
    end
    if inside(g.button, x, y) then
        apConnectNow()
        return Defines.Chain.PREEMPT
    end
    if inside(g.auto, x, y) then
        toggleAuto()
        return Defines.Chain.PREEMPT
    end
    if inside(g.solo, x, y) then
        toggleSolo()
        return Defines.Chain.PREEMPT
    end
    if problemLine() ~= nil and inside(g.message, x, y) then
        moduleShown = true
        return Defines.Chain.PREEMPT
    end
    return Defines.Chain.CONTINUE
end)

script.on_init(function()
    onMenu = false
    setCapture(false)
end)
script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function()
    onMenu = false
    setCapture(false)
    return Defines.Chain.CONTINUE
end)

-- FTL draws nothing more once it is told to close: the player gets the time to read why the game goes away.
local QUIT_AFTER_SECONDS = 2

local quitAfterSeconds = QUIT_AFTER_SECONDS

function apQuitDelayForTesting(seconds)
    quitAfterSeconds = seconds
end

local function frameSeconds()
    local ok, factor = pcall(function() return Hyperspace.FPS.SpeedFactor end)
    factor = ok and tonumber(factor) or nil
    return (factor and factor > 0) and math.min(factor * 0.0625, 0.25) or 1 / 60
end

local function drawQuitting()
    local w, h = 620, 96
    local x, y = math.floor((1280 - w) / 2), math.floor((720 - h) / 2)
    apUi.rect(0, 0, 1280, 720, "shade")
    apUi.rect(x, y, w, h, "window")
    apUi.outline(x, y, w, h, "border", 2)
    apUi.wrapped(12, x + 20, y + 18, w - 40, "title", quitting.text)
    if quitting.relaunch then
        apUi.text(10, x + 20, y + h - 26, w - 40, "dim", apT("restart.wait"))
    end
end

local function followQuit()
    pcall(drawQuitting)
    quitting.age = quitting.age + frameSeconds()
    if quitting.age >= quitAfterSeconds then
        if _G.apNetDisconnect then pcall(_G.apNetDisconnect) end
        local closed = pcall(function() Hyperspace.App:OnExit() end)
        connectLog(closed and "game close requested" or "close failed, do it by hand")
        quitting = nil
    end
end

function apQuitSoon(text, relaunch)
    quitting = { text = tostring(text), relaunch = relaunch == true, age = 0 }
    if quitAfterSeconds == 0 then
        followQuit()
    end
end

script.on_render_event(
    Defines.RenderEvents.MAIN_MENU,
    function() end,
    function()
        if quitting then
            followQuit()
            return
        end
        if not onMenu then
            pcall(resumeLast)

            if not soloTried then
                soloTried = true
                if _G.apSoloWasActive and _G.apSoloWasActive() and not seedActive() then
                    connectLog("solo run active at the last session: resuming")
                    pcall(_G.apSoloResume)
                end
            end

            local chosen = _G.apNetRecall ~= nil and _G.apNetRecall(RELAUNCH_CONNECT_KEY) == 1
            if chosen then _G.apNetRemember(RELAUNCH_CONNECT_KEY, 0) end
            if not autoTried and (autoActive() or chosen) and not seedActive() then
                autoTried = true
                local state = apConnectState()
                if state.slot ~= "" then
                    connectLog("automatic connection: " .. state.uri .. ":" .. state.port)
                    pcall(apConnectNow)
                end
            end
        end
        pcall(followAttempt)
        if hangarOpen() then
            onMenu = false
            setCapture(false)
            return
        end
        onMenu = true
        local folded = _G.apHomeFolded ~= nil and apHomeFolded()
        setCapture(not seedActive() and not folded and currentQuestion() == nil and not moduleWindowOpen())
        takeTyped()

        -- Backspace held: after a short wait, one more character goes every few frames.
        if backspaceFrames ~= nil then
            backspaceFrames = backspaceFrames + 1
            if backspaceFrames >= BACKSPACE_DELAY and (backspaceFrames - BACKSPACE_DELAY) % BACKSPACE_EVERY == 0 then
                deleteBack(FIELDS[focus])
            end
        end

        local question = currentQuestion()
        if folded then
            _G.apHomeStackBottom = home() + 14
        elseif seedActive() then
            pcall(drawStatus)
        else
            pcall(drawForm)
        end
        if moduleWindowOpen() then
            pcall(drawModule)
        elseif question ~= nil then
            pcall(drawQuestion, question)
        elseif _G.apSavesDraw then
            apSavesDraw()
        end
    end
)

connectLog("connection panel loaded (home screen)")
