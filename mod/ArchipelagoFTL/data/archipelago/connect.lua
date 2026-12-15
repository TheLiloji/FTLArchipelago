-- Set while FTL closes itself: nothing on the menu answers any more.
local quitting = nil

local TAG = "[AP-connect] "

local function connectLog(message)
    log(TAG .. message)
end

local ui = apUi

-- The panel is a window of the game: the light frame of its Options window around a dark well, the hangar's
-- labels and the pause menu's buttons. WINDOW is its outside, glow included; the well sits in it.
local WINDOW = { x = 12, w = 396, bottom = 694 }
local HEADER = 34
local PAD = 12
-- The content stands further in than the well's own rim, so the slots around fields and buttons keep clear of it.
local INSET = 18
local ROW_H = 32
local LABEL_W = 100
local BUTTON_H = 24
local LINE_H = 16
local STATUS_H = 190
local QUESTION = { x = 320, y = 190, w = 640, h = 250 }
local QUESTION_BUTTON_H = 26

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
    return currentQuestion() ~= nil or (_G.apSavesIsOpen ~= nil and apSavesIsOpen())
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

-- The network module is missing (Hyperspace's own library in the FTL folder): said as soon as the home screen
-- shows, not only after a click on Connect, since nothing else can work. Demo mode still does.
local function moduleMissing()
    return _G.apNetModuleMissing ~= nil and apNetModuleMissing() == true and _G.apSoloEnabled ~= true
end

-- The lines under the buttons: the last message, or the keys. A long message (the network module missing)
-- takes the keys' place and the window grows to hold it.
local function messageLines(width)
    local lines = {}
    local said = message
    if said == nil and moduleMissing() then said = apT("connect.no_module") end
    if said == apT("connect.no_module") then
        lines[1] = { apT("connect.no_module.title"), "bad", 12 }
        for _, line in ipairs(ui.lines(9, said, width, 20)) do lines[#lines + 1] = { line, "text" } end
        return lines
    end
    if said ~= nil then
        for _, line in ipairs(ui.lines(9, said, width, 20)) do lines[#lines + 1] = { line, messageTone } end
    end
    if said == nil or #lines <= 2 then
        for _, line in ipairs(ui.lines(9, apT("connect.keys"), width, 20)) do lines[#lines + 1] = { line, "dim" } end
    end
    return lines
end

local function geometry()
    local wellX, wellW = WINDOW.x + 10, WINDOW.w - 20
    local x, w = wellX + INSET, wellW - INSET * 2
    local lines = messageLines(w)
    local textH = 0
    for _, line in ipairs(lines) do textH = textH + LINE_H + (line[3] and 4 or 0) end
    local wellH = PAD + #FIELDS * ROW_H + ROW_H + BUTTON_H + 14 + textH + PAD
    local height = HEADER + wellH + 12
    local top = WINDOW.bottom - height
    local g = { window = { x = WINDOW.x, y = top, w = WINDOW.w, h = height }, fields = {}, lines = lines }
    g.panel = g.window
    g.well = { x = wellX, y = top + HEADER, w = wellW, h = wellH }
    local y = g.well.y + PAD + 4
    for index = 1, #FIELDS do
        g.fields[index] = { x = x + LABEL_W, y = y, w = w - LABEL_W, h = 22 }
        y = y + ROW_H
    end
    g.auto = { x = x, y = y + 3, w = w, h = 16 }
    g.saves = { x = x + w - 110, y = y, w = 110, h = 22 }
    y = y + ROW_H
    local primaryW = math.floor((w - 14) * 0.55)
    g.button = { x = x, y = y, w = primaryW, h = BUTTON_H }
    g.solo = { x = x + primaryW + 14, y = y, w = w - primaryW - 14, h = BUTTON_H }
    g.message = { x = x, y = y + BUTTON_H + 14, w = w }

    local statusTop = WINDOW.bottom - STATUS_H
    g.status = { x = WINDOW.x, y = statusTop, w = WINDOW.w, h = STATUS_H }
    g.statusWell = { x = wellX, y = statusTop + HEADER, w = wellW, h = STATUS_H - HEADER - 12 }
    g.leave = { x = x, y = WINDOW.bottom - 12 - PAD - BUTTON_H - 4, w = w - 124, h = BUTTON_H }
    g.savesStatus = { x = x + w - 110, y = g.leave.y, w = 110, h = BUTTON_H }

    g.question = QUESTION
    local buttonsTop = QUESTION.y + QUESTION.h - 12 - PAD - QUESTION_BUTTON_H - 4
    local buttonWidth = math.floor((QUESTION.w - 20 - PAD * 2 - 18) / 2)
    g.resetYes = { x = QUESTION.x + 10 + PAD, y = buttonsTop, w = buttonWidth, h = QUESTION_BUTTON_H }
    g.resetNo = { x = QUESTION.x + 10 + PAD + buttonWidth + 18, y = buttonsTop, w = buttonWidth,
                  h = QUESTION_BUTTON_H }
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

-- The window's title, in dark ink on its light frame: the game's button font when it fits, a plain one if not.
local function header(box, value)
    local word = ui.upper(value)
    local room = box.w - 40
    if ui.width(ui.FONT_BUTTON, word) <= room then
        ui.text(ui.FONT_BUTTON, box.x + 20, box.y + 12, room, "ink", word)
    else
        ui.text(12, box.x + 20, box.y + 14, room, "ink", word)
    end
end

local function drawQuestion(question)
    local g = geometry()
    local q = g.question
    ui.shade()
    ui.gameWindow(q.x, q.y, q.w, q.h)
    header(q, question.title)
    local well = { x = q.x + 10, y = q.y + HEADER, w = q.w - 20, h = q.h - HEADER - 12 }
    ui.gameWell(well.x, well.y, well.w, well.h)
    ui.wrapped(10, well.x + PAD + 4, well.y + PAD + 4, well.w - PAD * 2 - 8, "text", question.text)
    ui.gameSlot(g.resetYes)
    ui.gameButton("connect.question.yes", g.resetYes, apT(question.yes), false)
    ui.gameSlot(g.resetNo)
    ui.gameButton("connect.question.no", g.resetNo, apT(question.no), false)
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

    for index, field in ipairs(FIELDS) do
        drawField(index, field, g.fields[index])
    end

    local savesW = profilesOn() and (g.saves.w + 12) or 0
    ui.gameCheckbox(g.auto.x, g.auto.y, autoActive(), apT("connect.auto"), g.auto.w - savesW, ui.hovered(g.auto))
    if profilesOn() then
        ui.gameSlot(g.saves)
        ui.gameButton("connect.saves", g.saves, apT("saves.button"), false, false)
    end
    ui.gameSlot(g.button)
    ui.gameButton("connect.go", g.button, apT(attempt ~= nil and "connect.button.busy" or "connect.button"), false,
        attempt ~= nil)
    ui.gameSlot(g.solo)
    ui.gameButton("connect.solo", g.solo, apT("connect.solo"), false)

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
    header(s, apT("hud.title"))
    ui.gameWell(well.x, well.y, well.w, well.h)

    local status
    if solo then
        status = apT("dash.status.solo")
    elseif online then
        status = apT("dash.status.online", { slot = tostring(_G.apOwnSlotName and apOwnSlotName() or "?") })
    else
        status = apT("dash.status.offline")
    end
    local x, w = well.x + INSET, well.w - INSET * 2
    local y = well.y + PAD
    ui.rect(x, y + 5, 8, 8, (solo or online) and "good" or "warn")
    ui.text(12, x + 16, y, w - 16, "title", status)

    local counts = _G.apCheckCount and apCheckCount() or { sent = 0, total = 0 }
    if counts.total > 0 then
        local line = apT("dash.checks.count", { done = counts.sent, total = counts.total })
        ui.text(10, x, y + 26, w - 60, "text", apT("dash.checks.title") .. "  " .. line)
        ui.textRight(10, x + w, y + 26, 60, "dim",
            apT("dash.percent", { n = math.floor(100 * counts.sent / counts.total) }))
        ui.bar(x, y + 44, w, 5, counts.sent / counts.total, counts.sent >= counts.total and "good" or "game_light")
    end
    if _G.apSeedSummaryLine then
        ui.text(9, x, y + 56, w, "dim", apSeedSummaryLine())
    end
    ui.text(9, x, y + 74, w, "dim", apT("connect.keys.run"))
    ui.gameSlot(g.leave)
    ui.gameButton("connect.leave", g.leave, apT(solo and "connect.solo.stop" or "connect.disconnect"), false)
    if profilesOn() then
        ui.gameSlot(g.savesStatus)
        ui.gameButton("connect.saves.status", g.savesStatus, apT("saves.button"), false)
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
        message, messageTone = apT("connect.no_module"), "warn"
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
    if onMenu and currentQuestion() ~= nil then
        return Defines.Chain.PREEMPT
    end
    if not onMenu or seedActive() then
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
    local question = currentQuestion()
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
        setCapture(not seedActive() and currentQuestion() == nil)
        takeTyped()

        -- Backspace held: after a short wait, one more character goes every few frames.
        if backspaceFrames ~= nil then
            backspaceFrames = backspaceFrames + 1
            if backspaceFrames >= BACKSPACE_DELAY and (backspaceFrames - BACKSPACE_DELAY) % BACKSPACE_EVERY == 0 then
                deleteBack(FIELDS[focus])
            end
        end

        local question = currentQuestion()
        if seedActive() then
            pcall(drawStatus)
        else
            pcall(drawForm)
        end
        if question ~= nil then
            pcall(drawQuestion, question)
        elseif _G.apSavesDraw then
            apSavesDraw()
        end
    end
)

connectLog("connection panel loaded (home screen)")
