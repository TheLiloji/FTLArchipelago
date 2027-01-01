local TAG = "[AP-notify] "

-- FTL keeps the text of every message (and the tests read it there), but the mod draws them itself.
local HIDDEN_X = -4000

-- In seconds of real time: counted in frames, a message lasted half as long on a 120 Hz screen, and a blink with
-- FTL's frame limit off.
local TOAST = {
    life = 6,
    fade = 0.75,
    max = 4,
    keptLife = 15,
    readingSpeed = 15,
    width = { run = 300, menu = 376 },
    gap = 6,
}

local AREA = {
    run = { x = 12, bottom = 588 },
    -- The home screen's notifications stop above 548: Multiverse draws its band of planets from 555 down.
    menu = { x = 22, top = 156, bottom = 548, urgentBottom = 696 },
}

local toasts = {}
local area = "run"
local hidden = false

local function configureDisplay()
    local ok, err = pcall(function()
        local helper = Hyperspace.PrintHelper.GetInstance()
        helper.x = HIDDEN_X
        helper.messageLimit = 6
        helper.duration = 7
    end)
    if not ok then
        log(TAG .. "display setup failed: " .. tostring(err))
    end
end

-- A kept message (the goal) is not pushed out by the burst of items that often follows it.
local function push(text, tone, kept, urgent)
    text = tostring(text)
    -- A long message stays long enough to be read: about fifteen characters a second, plus two to find it.
    local reading = 2 + #text / TOAST.readingSpeed
    toasts[#toasts + 1] = { text = text, tone = tone or "text", age = 0,
                            life = math.max(kept and TOAST.keptLife or TOAST.life, reading), kept = kept,
                            urgent = urgent }
    while #toasts > TOAST.max do
        local oldest = 1
        for index, toast in ipairs(toasts) do
            if not toast.kept then oldest = index break end
        end
        table.remove(toasts, oldest)
    end
end

-- Takes back a message that is no longer true, such as a refusal the player just answered.
function apNotifyWithdraw(text)
    for index = #toasts, 1, -1 do
        if toasts[index].text == tostring(text) then
            table.remove(toasts, index)
        end
    end
end

function apNotifyHide(value)
    hidden = value == true
end

function apNotifyPlaceMenu()
    area = "menu"
end

function apNotifyPlaceRun()
    area = "run"
end

local function toastHeight(text, w)
    return 12 + apUi.lineCount(10, w, text) * math.max(14, apUi.lineHeight(10, 14))
end

-- FTL's own clock: SpeedFactor counts sixteenths of a second. A long stall (loading) does not wipe the messages.
local function frameSeconds()
    local ok, factor = pcall(function() return Hyperspace.FPS.SpeedFactor end)
    factor = ok and tonumber(factor) or nil
    if factor == nil or factor <= 0 then
        return 1 / 60
    end
    return math.min(factor * 0.0625, 0.25)
end

function apDrawToasts()
    if hidden or #toasts == 0 then
        return
    end
    local ui = apUi
    local w = TOAST.width[area]
    local y = AREA.run.bottom
    if area == "menu" then
        y = math.max(AREA.menu.top, (_G.apHomeStackBottom or 0) + 8)
    end
    for _, toast in ipairs(toasts) do toast.shown = false end
    for index = #toasts, 1, -1 do
        local toast = toasts[index]
        local h = toastHeight(toast.text, w - 28)
        local left = toast.life - toast.age
        local alpha = left < TOAST.fade and math.max(0, left / TOAST.fade) or 1
        local top = area == "menu" and y or (y - h)
        -- An urgent one (CONTINUE refused) may run over Multiverse's band: unseen, the click would look dead.
        local bottom = toast.urgent and AREA.menu.urgentBottom or AREA.menu.bottom
        if area == "menu" and top + h > bottom then break end
        local x = AREA[area].x
        -- A plain dark strip with a thin coloured mark: several at once must stay quiet, no rim around them.
        ui.rect(x, top, w, h, "window", (area == "menu" and 0.7 or 0.92) * alpha)
        ui.rect(x, top, 2, h, toast.tone, alpha)
        -- As much room on the right as on the left of the text: a long word in German stopped against the edge.
        ui.wrapped(10, x + 14, top + 6, w - 28, "text", toast.text, alpha)
        toast.shown = true
        if area == "menu" then
            y = y + h + TOAST.gap
        else
            y = top - TOAST.gap
        end
    end
    local step = frameSeconds()
    for index = #toasts, 1, -1 do
        -- A message with no room under the home card waits for its turn (or for the run) instead of running out unseen.
        if toasts[index].shown or area ~= "menu" then
            toasts[index].age = toasts[index].age + step
        end
        if toasts[index].age >= toasts[index].life then
            table.remove(toasts, index)
        end
    end
end

function apToastsForTesting()
    return toasts
end

local GROUP_ABOVE = 3
local pendingChecks = {}
local pendingItems = {}
local pendingAboard = {}

local function itemLine(item)
    if item.fromServer then
        return apT("item.received.server", { item = item.name })
    elseif item.sender and item.sender ~= "" then
        return apT("item.received.from", { item = item.name, sender = item.sender })
    end
    return apT("item.received", { item = item.name })
end

-- Items sent one after the other (!getitem, a fight won) come a few frames apart: they wait for a short quiet moment
-- so they make one line (about a second at the game's 57 ticks a second), never longer than ITEM_WAIT_MAX. Items
-- still in the queue, not handed out yet, are waited for too: delivery runs only every 120 ticks.
local ITEM_SETTLE, ITEM_WAIT_MAX = 60, 300
local itemQuiet, itemWaited = 0, 0

function apNotifyItem(itemName, sender, fromServer)
    pendingItems[#pendingItems + 1] = { name = tostring(itemName), sender = sender,
                                        fromServer = fromServer }
    itemQuiet = 0
end

-- The copy of an item received earlier, put aboard now: copies that come aboard together make one line too.
function apNotifyAboard(label)
    pendingAboard[#pendingAboard + 1] = tostring(label)
    itemQuiet = 0
end

-- found: what the check sends, when the server told us ({ item, slot, mine }).
-- held: the server could not take it yet (connection lost), it goes out later.
function apNotifyCheck(locationName, found, held)
    pendingChecks[#pendingChecks + 1] = { name = tostring(locationName), found = found, held = held == true }
end

local function checkLine(check)
    local found = check.found
    if found == nil then
        return apT("check.sent", { location = check.name })
    elseif found.mine then
        return apT("check.sent.item.self", { location = check.name, item = found.item })
    end
    return apT("check.sent.item", { location = check.name, item = found.item, slot = found.slot })
end

local pendingWaiting = {}
-- Items already announced as waiting: said once, the Journal of the TAB lists them with the reason until they come.
local toldWaiting = {}
local pendingShopHints = {}

function apNotifyWaiting(itemName)
    local name = tostring(itemName)
    if toldWaiting[name] then
        return
    end
    toldWaiting[name] = true
    pendingWaiting[#pendingWaiting + 1] = name
end

-- A hint on one of our own AP STORE packages: several seen at once make one line, the TAB lists them.
function apNotifyShopHint(text)
    pendingShopHints[#pendingShopHints + 1] = tostring(text)
end

local function flushWaiting()
    if #pendingWaiting > 0 then
        -- The same count as the Journal's tab: everything that waits, not only what just joined.
        local total = _G.apFillerWaitingItems and #apFillerWaitingItems() or 0
        total = math.max(total, #pendingWaiting)
        local line = total == 1 and apT("item.waiting", { name = pendingWaiting[1] })
            or apT("item.waiting.many", { n = total })
        print(line)
        push(line, "title")
        pendingWaiting = {}
    end
    -- Once nothing waits any more, an item that waits again is a new story, worth one line.
    if next(toldWaiting) ~= nil and _G.apFillerWaitingItems and #apFillerWaitingItems() == 0 then
        toldWaiting = {}
    end
end

local pendingUnlocked = {}

function apNotifyUnlocked(label, aboard)
    pendingUnlocked[#pendingUnlocked + 1] = { name = tostring(label), aboard = aboard == true }
end

local function flushUnlocked()
    if #pendingUnlocked == 0 then
        return
    end
    local line
    if #pendingUnlocked == 1 then
        local one = pendingUnlocked[1]
        line = apT(one.aboard and "shop.unlocked.aboard" or "shop.unlocked", { item = one.name })
    else
        local names, aboard = {}, {}
        for _, entry in ipairs(pendingUnlocked) do
            names[#names + 1] = entry.name
            if entry.aboard then aboard[#aboard + 1] = entry.name end
        end
        line = apT("shop.unlocked.list", { items = table.concat(names, ", ") })
        if #aboard > 0 then
            line = line .. ". " .. apT("shop.unlocked.list.aboard", { items = table.concat(aboard, ", ") })
        end
    end
    print(apT("status.prefix", { message = line }))
    push(line, "title")
    pendingUnlocked = {}
end

local function flushShopHints()
    if #pendingShopHints == 0 then
        return
    end
    local line = #pendingShopHints == 1 and pendingShopHints[1]
        or apT("hint.shop.many", { n = #pendingShopHints })
    print(line)
    push(line, "title")
    pendingShopHints = {}
end

-- A quiet tick shows one line per entry; a burst (several checks/items landing at once,
-- e.g. after reconnecting) collapses to a single "N received" line instead of flooding it.
local function flushQueue(queue, lineFor, manyKey, tone)
    local count = #queue
    if count == 0 then
        return queue
    end
    if count <= GROUP_ABOVE then
        for _, entry in ipairs(queue) do
            local line = lineFor(entry)
            print(line)
            push(line, tone)
        end
    else
        local line = apT(manyKey, { n = count })
        print(line)
        push(line, tone)
    end
    return {}
end

-- A burst (the end of a fight, a reconnection) names what came in one line, the first few by name: a bare count
-- told nothing, and the Journal of the TAB lists the rest.
local LIST_NAMES = 5
-- Items that come in the same moment (a fight won, a reconnect) make one line from two on: three lines at once would
-- push each other out.
local ITEMS_ALONE = 1

local function flushItems(queue)
    if #queue <= ITEMS_ALONE then
        return flushQueue(queue, itemLine, nil, "good")
    end
    local names = {}
    for index = 1, math.min(LIST_NAMES, #queue) do names[#names + 1] = queue[index].name end
    local listed = table.concat(names, ", ")
    local line = #queue > LIST_NAMES and apT("item.received.list.more", { items = listed, n = #queue - LIST_NAMES })
        or apT("item.received.list", { items = listed })
    print(line)
    push(line, "good")
    return {}
end

local function flushAboard()
    if #pendingAboard == 0 then
        return
    end
    local names = {}
    for index = 1, math.min(LIST_NAMES, #pendingAboard) do names[#names + 1] = pendingAboard[index] end
    local listed = table.concat(names, ", ")
    if #pendingAboard > LIST_NAMES then
        listed = listed .. " (+" .. (#pendingAboard - LIST_NAMES) .. ")"
    end
    pendingAboard = {}
    apNotifyStatus(apT("item.aboard", { item = listed }))
end

local function flushAll(settle)
    local queued = _G.apFillerFreshCount and apFillerFreshCount() or 0
    if settle and #pendingItems + #pendingAboard > 0 and (itemQuiet < ITEM_SETTLE or queued > 0) and itemWaited < ITEM_WAIT_MAX then
        itemQuiet, itemWaited = itemQuiet + 1, itemWaited + 1
    else
        pendingItems = flushItems(pendingItems)
        flushAboard()
        itemQuiet, itemWaited = 0, 0
    end
    -- A burst made while the server is away must not say "sent".
    local checksKey = "check.sent.many"
    for _, entry in ipairs(pendingChecks) do
        if entry.held then
            checksKey = "check.held.many"
        end
    end
    pendingChecks = flushQueue(pendingChecks, checkLine, checksKey, "border")
    flushUnlocked()
    flushWaiting()
    flushShopHints()
end

script.on_internal_event(Defines.InternalEvents.ON_TICK, function() flushAll(true) end)

function apNotifyFlushForTesting()
    flushAll()
end

function apNotifyResetForTesting()
    pendingChecks = {}
    pendingItems = {}
    pendingAboard = {}
    itemQuiet, itemWaited = 0, 0
    pendingWaiting = {}
    toldWaiting = {}
    pendingShopHints = {}
    pendingUnlocked = {}
    toasts = {}
end

-- named: the line already starts with the trap's own name ("Fire Trap: ..."), so "Trap:" is not said twice.
function apNotifyTrap(description, named)
    local line = named and description or apT("trap.sprung", { what = description })
    print(line)
    push(line, "bad")
end

-- A blow from another world that is not a trap (a DeathLink): red like a trap, without the "Trap:" word.
function apNotifyAlert(description)
    print(description)
    push(description, "bad")
end

function apNotifyStatus(message)
    print(apT("status.prefix", { message = message }))
    push(message, "title")
end

function apNotifyKept(message)
    print(apT("status.prefix", { message = message }))
    push(message, "good", true)
end

-- The answer to a click on the home screen that does nothing else, such as CONTINUE refused: shown even low down.
function apNotifyUrgent(message)
    print(apT("status.prefix", { message = message }))
    apNotifyWithdraw(message)
    push(message, "warn", true, true)
end

-- A warning the player must not miss, such as a run that does not count: kept like the goal.
function apNotifyWarning(message)
    print(apT("status.prefix", { message = message }))
    push(message, "warn", true)
end

script.on_render_event(Defines.RenderEvents.GUI_CONTAINER, function() end, function()
    if (_G.apDashboardOpen and apDashboardOpen()) or (_G.apLoadoutOpen and apLoadoutOpen()) then return end
    pcall(apDrawToasts)
end)

configureDisplay()
script.on_init(function()
    configureDisplay()
    apNotifyPlaceRun()
end)
script.on_internal_event(Defines.InternalEvents.MAIN_MENU, configureDisplay)

log(TAG .. "display module loaded")
