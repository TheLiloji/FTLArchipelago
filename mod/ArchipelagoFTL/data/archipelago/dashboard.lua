local TAG = "[AP-dash] "


-- The window is Trapper444's frame (mod/art/trapper): a thin light rim with its glow, a tab on the top right
-- that holds the title, and inside it a dark honeycomb ground under the page buttons, the page and the footer.
-- FRAME is the body's outside, glow included; INSIDE is the honeycomb. Under Multiverse the same shapes come from
-- the game's own (blue) pictures. WINDOW is what a click must hit for the window to stay open.
local FRAME = { x = 132, y = 44, w = 1016, h = 614 }
local INSIDE = { x = FRAME.x + 14, y = FRAME.y + 18, w = FRAME.w - 28, h = FRAME.h - 40 }
local BUTTONS_Y, BUTTON_H = INSIDE.y + 18, 24
local TAB_GAP = 10
local PANEL = { x = 146, y = 112, w = 988, h = 484 }
local CONTENT = { x = 160, y = 122, w = 960, h = 466 }
local FOOTER_Y = 603
local WINDOW = { x = FRAME.x, y = FRAME.y - 44, w = FRAME.w, h = FRAME.h + 44 }
local PAD = 20
local GAP = 12

local PAGES = { "overview", "ships", "systems", "checks", "journal", "chat" }
local PAGE_TITLE = {
    overview = "dash.tab.overview", ships = "dash.tab.ships", systems = "dash.tab.systems",
    checks = "dash.tab.checks", journal = "dash.tab.journal", chat = "dash.tab.chat",
}

local CATEGORIES = { "shop", "sector", "victory", "achievement", "system", "crew", "fight", "other" }
local CATEGORY_TITLE = {
    shop = "dash.cat.shop", sector = "dash.cat.sector", victory = "dash.cat.victory",
    achievement = "dash.cat.achievement", system = "dash.cat.system", crew = "dash.cat.crew",
    fight = "dash.cat.fight",
    other = "dash.cat.other",
}

local HISTORY_MAX = 200

local state = {
    open = false,
    page = 1,
    category = 1,
    scroll = {},
    wasPaused = nil,
    areas = {},
    chatInput = "",
    shift = false,
    ctrl = false,
}

_G.apReceivedHistory = _G.apReceivedHistory or {}

local function dashLog(message)
    log(TAG .. message)
end

local ui = apUi
local color, rect, outline, width = ui.color, ui.rect, ui.outline, ui.width
local text, textRight, textCenter, bar = ui.text, ui.textRight, ui.textCenter, ui.bar
local inside, mouse, hovered = ui.inside, ui.mouse, ui.hovered

-- The window takes FTL's own pictures, so it looks like the game it runs in: Multiverse replaces them with its
-- blue ones. The colours of the mod's own drawing follow: light text on the brown panels, dark ink on the light
-- body and tabs.
local THEME_COLORS = {
    vanilla = {
        border = { 0.47, 0.78, 0.75, 1.0 }, accent = { 0.18, 0.35, 0.36, 1.0 }, title = { 0.93, 0.95, 0.93, 1.0 },
        hover = { 0.29, 0.24, 0.25, 1.0 }, faint = { 0.12, 0.10, 0.10, 1.0 }, card = { 0.22, 0.18, 0.19, 1.0 },
        panel_edge = { 0.33, 0.50, 0.48, 1.0 }, label = { 0.92, 0.96, 0.90, 1.0 }, header = { 1.0, 1.0, 1.0, 1.0 },
        ink = { 0.11, 0.11, 0.11, 1.0 }, select = { 1.0, 0.86, 0.30, 1.0 },
        dim = { 0.80, 0.77, 0.75, 1.0 }, useful = { 0.66, 0.80, 1.0, 1.0 }, good = { 0.60, 0.92, 0.60, 1.0 },
    },
    multiverse = {
        border = { 0.35, 0.67, 1.0, 1.0 }, accent = { 0.20, 0.43, 0.78, 1.0 }, title = { 0.78, 0.87, 1.0, 1.0 },
        hover = { 0.13, 0.21, 0.34, 1.0 }, faint = { 0.05, 0.08, 0.14, 1.0 }, card = { 0.09, 0.15, 0.25, 1.0 },
        window = { 0.05, 0.09, 0.17, 0.97 }, panel_edge = { 0.27, 0.45, 0.72, 1.0 }, label = { 0.87, 0.90, 1.0, 1.0 },
        header = { 1.0, 1.0, 1.0, 1.0 }, ink = { 0.05, 0.09, 0.17, 1.0 }, select = { 0.35, 0.67, 1.0, 1.0 },
        dim = { 0.72, 0.80, 0.94, 1.0 }, good = { 0.60, 0.92, 0.60, 1.0 },
    },
}

local function themeName()
    return _G.apGameName == "FTL Multiverse" and "multiverse" or "vanilla"
end

-- Panels are plain dark cards with cut corners and a thin dull rim, like the panels of FTL's store, laid in the
-- dark well of the page: no texture under the text and no bright rim, so ten of them on a page stay quiet.
-- edge, when given, draws a 2 pixel rim in its colour (a ship still to play, a system complete, the selected
-- category); tone fills it.
local CUT = 3

-- Trapper's honeycomb, laid from INSIDE's corner so every piece of it lines up with the rest. Under Multiverse
-- it lies over the game's blue, thinner, so the blue shows through.
local HEX = "dash_hex.png"
local function hexAlpha()
    return themeName() == "multiverse" and 0.55 or 1
end

local function hexPart(x, y, w, h, alpha)
    local texture = ui.image(HEX)
    if not texture then return false end
    local sx, sy = math.max(0, x - INSIDE.x), math.max(0, y - INSIDE.y)
    ui.blitPart(texture, sx, sy, math.min(w, texture.width - sx), math.min(h, texture.height - sy), x, y, w, h,
        false, false, alpha)
    return true
end

-- The window's dark ground at one place: the game's dark, then the honeycomb.
local function ground(x, y, w, h)
    local well = ui.gamePicture("escape")
    if well then
        ui.blitPart(well, 21, 22, 1, 1, x, y, w, h)
    else
        rect(x, y, w, h, "faint")
    end
    hexPart(x, y, w, h, hexAlpha())
end

local function cutFill(x, y, w, h, tone, alpha)
    -- A plain panel gets the honeycomb over its colour, faint, as Trapper's panels do.
    local paint = function(px, py, pw, ph)
        rect(px, py, pw, ph, tone, alpha)
        if tone == "card" and (alpha or 1) >= 1 then hexPart(px, py, pw, ph, 0.35) end
    end
    paint(x, y + CUT, w, h - 2 * CUT)
    for i = 0, CUT - 1 do
        local inset = CUT - i
        paint(x + inset, y + i, w - 2 * inset, 1)
        paint(x + inset, y + h - 1 - i, w - 2 * inset, 1)
    end
end

local function cutRim(x, y, w, h, tone)
    rect(x + CUT, y, w - 2 * CUT, 1, tone)
    rect(x + CUT, y + h - 1, w - 2 * CUT, 1, tone)
    rect(x, y + CUT, 1, h - 2 * CUT, tone)
    rect(x + w - 1, y + CUT, 1, h - 2 * CUT, tone)
    for i = 1, CUT - 1 do
        rect(x + CUT - i, y + i, 1, 1, tone)
        rect(x + w - 1 - CUT + i, y + i, 1, 1, tone)
        rect(x + CUT - i, y + h - 1 - i, 1, 1, tone)
        rect(x + w - 1 - CUT + i, y + h - 1 - i, 1, 1, tone)
    end
end

local function card(x, y, w, h, tone, edge)
    cutFill(x, y, w, h, tone or "card")
    if edge then
        cutRim(x, y, w, h, edge)
        cutRim(x + 1, y + 1, w - 2, h - 2, edge)
    else
        cutRim(x, y, w, h, "panel_edge")
    end
end

local function label(x, y, w, key, params)
    text(9, x, y, w, "label", apT(key, params))
end

local function inside(area, x, y)
    return area ~= nil and x >= area.x and x <= area.x + area.w and y >= area.y and y <= area.y + area.h
end

local function mouse()
    if _G.apMousePosition then
        return apMousePosition(-1, -1)
    end
    return -1, -1
end

local function hovered(area)
    local mx, my = mouse()
    return inside(area, mx, my)
end


-- The hangar keeps bStartedGame on and shows each ship browsed as the player's, and the title screen keeps it
-- after a run: neither is a run.
local function inHangar()
    local ok, open = pcall(function() return Hyperspace.App.menu.shipBuilder.bOpen == true end)
    return ok and open
end

local function inRun()
    local ok, running = pcall(function()
        local app = Hyperspace.App
        return app.world.bStartedGame == true and app.menu.bOpen ~= true and app.menu.shipBuilder.bOpen ~= true
    end)
    return ok and running
end

local function hasSeed()
    local contract = _G.apContractState
    return contract ~= nil and contract.connected == true
end

local function categoryOf(key)
    key = tostring(key)
    if key:sub(1, 5) == "shop:" then return "shop" end
    if key:sub(1, 4) == "sys:" or key:find(":sys:", 1, true) then return "system" end
    if key:sub(1, 5) == "crew:" then return "crew" end
    if key:find(":fight:", 1, true) or key:find(":sfight:", 1, true) then return "fight" end
    if key:sub(1, 4) == "ach:" then return "achievement" end
    if key:find(":sector:", 1, true) then return "sector" end
    if key:sub(-8) == ":victory" then return "victory" end
    if key:find(":ach:", 1, true) or key:find("ACH_", 1, true) then return "achievement" end
    return "other"
end

local function sentCheck(key)
    return _G.apCheckAlreadySent ~= nil and apCheckAlreadySent(key) == true
end

local function checkBook()
    local book = { total = 0, done = 0, byCategory = {} }
    for _, name in ipairs(CATEGORIES) do
        book.byCategory[name] = { total = 0, done = 0, remaining = {}, sent = {} }
    end
    local names = ((_G.apContractState or {}).locNames) or {}
    for key, name in pairs(names) do
        local entry = book.byCategory[categoryOf(key)]
        entry.total = entry.total + 1
        book.total = book.total + 1
        if sentCheck(key) then
            entry.done = entry.done + 1
            book.done = book.done + 1
            entry.sent[#entry.sent + 1] = { key = key, name = tostring(name), sent = true }
        else
            local place = categoryOf(key) == "shop" and _G.apShopPlace and apShopPlace(key) or nil
            entry.remaining[#entry.remaining + 1] = { key = key, raw = tostring(name),
                name = place and (tostring(name) .. " (" .. place .. ")") or tostring(name) }
        end
    end
    local function natural(name)
        return (name:gsub("%d+", function(digits) return string.format("%09d", tonumber(digits)) end))
    end
    for _, entry in pairs(book.byCategory) do
        table.sort(entry.remaining, function(a, b) return natural(a.name) < natural(b.name) end)
        table.sort(entry.sent, function(a, b) return natural(a.name) < natural(b.name) end)
    end
    return book
end

local function layoutName(base, index)
    local suffix = ((_G.apGameData or {}).variantSuffix or {})[index] or ""
    return base .. suffix
end

local function unlockedLayouts()
    local set = {}
    for _, name in ipairs(((_G.apInventory or {}).ships) or {}) do
        set[name] = true
    end
    return set
end

local function shipRows()
    local unlocked = unlockedLayouts()
    local book = ((_G.apContractState or {}).locNames) or {}
    local rows, open, total = {}, 0, 0
    for _, ship in ipairs(apSeedShips()) do
        local row = { base = ship.name, layouts = {}, remaining = 0, playable = false }
        row.label = _G.apShipLabel and apShipLabel(ship.name) or ship.name
        row.species = _G.apShipSpecies and apShipSpecies(ship.name) or nil
        for index = 0, (ship.layouts or 1) - 1 do
            local name = layoutName(ship.name, index)
            if not _G.apLayoutInSeed or apLayoutInSeed(name) then
                -- Received, but its ship's key (Type A) is not yet: the hangar cannot open it.
                local waiting = unlocked[name] == true and _G.apLayoutWaitsForKey ~= nil and apLayoutWaitsForKey(name)
                row.layouts[#row.layouts + 1] = { name = name, letter = string.char(65 + index),
                                                  unlocked = unlocked[name] == true and not waiting,
                                                  waiting = waiting }
                total = total + 1
                if unlocked[name] and not waiting then
                    open = open + 1
                    row.playable = true
                    if _G.apVictoryStillCounts and apVictoryStillCounts(name) then
                        row.victoryCounts = true
                    end
                end
            end
        end
        for key in pairs(book) do
            -- A class name can hold an underscore itself (Multiverse's PLAYER_SHIP_AUTO_FED).
            -- Ship Victories seeds share their checks per cruiser: "cruiser:PLAYER_SHIP_HARD:sector:2".
            local prefix = tostring(key):match("^(PLAYER_SHIP_[%w_]+)")
                or tostring(key):match("^cruiser:(PLAYER_SHIP_[%w_]-):")
            if prefix and prefix:gsub("_[23]$", "") == ship.name and not sentCheck(key) then
                row.remaining = row.remaining + 1
            end
        end
        if #row.layouts > 0 then
            rows[#rows + 1] = row
        end
    end
    return rows, open, total
end

local function systemsAboard()
    local aboard = {}
    if not inRun() then return aboard end
    pcall(function()
        local list = Hyperspace.ships.player.vSystemList
        for i = 0, list:size() - 1 do
            aboard[Hyperspace.ShipSystem.SystemIdToName(list[i].iSystemType)] = true
        end
    end)
    return aboard
end

local function systemRows()
    local aboard = systemsAboard()
    local inventory = _G.apInventory or {}
    local caps = inventory.systemCaps or {}
    local starts = inventory.startingUpgrades or {}
    local rows, unlockedCount = {}, 0
    for _, system in ipairs(((_G.apGameData or {}).systems) or {}) do
        local cap = caps[system.id] or 0
        local bonus = _G.apShipCapBonus and apShipCapBonus(system.id) or 0
        local total = _G.apSystemCapTotal and apSystemCapTotal(system.id) or nil
        local unlocked
        if _G.apSystemUnlocked then
            unlocked = apSystemUnlocked(system.id)
        else
            unlocked = cap > 0 or bonus > 0
        end
        rows[#rows + 1] = {
            id = system.id,
            name = _G.apSystemLabel and apSystemLabel(system.id) or system.id,
            locked = not unlocked,
            aboard = aboard[system.id] == true,
            received = math.max(0, cap - 1) + bonus,
            total = total,
            start = starts[system.id] or 0,
        }
        if unlocked then unlockedCount = unlockedCount + 1 end
    end
    return rows, unlockedCount, starts.reactor or 0
end

local function startLevels()
    local levels = 0
    for name, count in pairs(((_G.apInventory or {}).startingUpgrades) or {}) do
        if name ~= "reactor" and count and count > 0 then
            levels = levels + count
        end
    end
    return levels
end

local function statusLine()
    if _G.apSoloEnabled then
        return apT("dash.status.solo"), "good"
    end
    if _G.apNetConnected and apNetConnected() and hasSeed() then
        local slot = _G.apOwnSlotName and apOwnSlotName() or "?"
        return apT("dash.status.online", { slot = tostring(slot) }), "good"
    end
    if hasSeed() then
        return apT("dash.status.offline"), "warn"
    end
    return apT("dash.status.noseed"), "dim"
end

local JOURNAL_SAVED = 40
local journalFor = nil
-- Each launch of FTL is a session: the journal tells what came while away, during this one, and before.
local sessionFor, sessionNo = nil, 1

-- Per seed and per slot: the slots of one multiworld share its seed, not their items.
function apJournalKey()
    return "ap_journal_" .. tostring(_G.apSeedFingerprint and apSeedFingerprint() or 0) .. apSlotSuffix()
end

local journalKey = apJournalKey

-- The journal is kept per seed in the network module's memory, so it survives a restart.
local function loadJournal()
    local key = journalKey()
    if not hasSeed() or (journalFor == key and #_G.apReceivedHistory > 0) then
        return
    end
    journalFor = key
    if sessionFor ~= key and _G.apNetRecall and _G.apNetRemember then
        sessionFor = key
        sessionNo = (tonumber(apNetRecall(key .. "_session")) or 0) + 1
        apNetRemember(key .. "_session", sessionNo)
    end
    local stored = _G.apNetRecallText and apNetRecallText(key) or ""
    local history = {}
    for entry in stored:gmatch("[^\30]+") do
        local item, sender, class, mark = entry:match("^([^\31]*)\31?([^\31]*)\31?([^\31]*)\31?(.*)$")
        if item and item ~= "" then
            local session, away = tostring(mark or ""):match("^(%d+)(a?)$")
            history[#history + 1] = { item = item, sender = sender ~= "" and sender or nil,
                                      class = class ~= "" and class or nil,
                                      session = tonumber(session) or 0, away = away == "a" }
        end
    end
    _G.apReceivedHistory = history
end

local function saveJournal()
    if not _G.apNetRememberText then return end
    local parts = {}
    for index = 1, math.min(JOURNAL_SAVED, #_G.apReceivedHistory) do
        local entry = _G.apReceivedHistory[index]
        parts[#parts + 1] = entry.item .. "\31" .. (entry.sender or "") .. "\31" .. (entry.class or "")
            .. "\31" .. tostring(entry.session or 0) .. (entry.away and "a" or "")
    end
    apNetRememberText(journalKey(), table.concat(parts, "\30"))
end

-- The server sends every item again at each connection; its index tells the new ones apart.
local function alreadyInJournal(index)
    if index == nil or index < 0 or not _G.apNetRecall then
        return false
    end
    local key = journalKey() .. "_last"
    if index < apNetRecall(key) then
        return true
    end
    apNetRemember(key, index + 1)
    return false
end

function apJournalNewLaunchForTesting()
    sessionFor, journalFor = nil, nil
end

-- Another game on the same seed name: the journal starts over with the server's list.
function apJournalForget()
    if _G.apNetRememberText then
        apNetRememberText(journalKey(), "")
    end
    if _G.apNetRemember then
        apNetRemember(journalKey() .. "_last", 0)
    end
    journalFor = journalKey()
    _G.apReceivedHistory = {}
end

function apRecordReceived(itemName, sender, index, class)
    loadJournal()
    if alreadyInJournal(index) then
        return
    end
    local own = _G.apOwnSlotName and apOwnSlotName() or nil
    if sender ~= nil and own ~= nil and tostring(sender) == tostring(own) then
        sender = nil
    end
    local history = _G.apReceivedHistory
    local away = _G.apNetItemFromFullList ~= nil and apNetItemFromFullList()
    table.insert(history, 1, { item = tostring(itemName), sender = sender, class = class,
                               session = sessionNo, away = away })
    while #history > HISTORY_MAX do
        table.remove(history)
    end
    saveJournal()
end


local function scrollList(id, area, rows, lineH, draw)
    -- The last line needs no gap below it.
    local visible = math.max(1, math.floor((area.h + (area.gap or 0)) / lineH))
    local maxOffset = math.max(0, #rows - visible)
    local offset = math.min(state.scroll[id] or 0, maxOffset)
    state.scroll[id] = offset
    state.areas["scroll:" .. id] = { x = area.x, y = area.y, w = area.w, h = area.h, max = maxOffset }
    for i = 1, visible do
        local row = rows[offset + i]
        if row == nil then break end
        draw(row, area.x, area.y + (i - 1) * lineH, area.w - (maxOffset > 0 and 10 or 0))
    end
    if maxOffset > 0 then
        local trackH = area.h
        local thumbH = math.max(20, math.floor(trackH * visible / #rows))
        local thumbY = area.y + math.floor((trackH - thumbH) * offset / maxOffset)
        rect(area.x + area.w - 4, area.y, 4, trackH, "faint")
        rect(area.x + area.w - 4, thumbY, 4, thumbH, "border")
    end
end


local function drawNoSeed(x, y, w)
    text(12, x + 16, y + 14, w - 32, "warn", apT("hud.no_seed"))
    Graphics.CSurface.GL_SetColor(color("dim"))
    Graphics.freetype.easy_printAutoNewlines(10, x + 16, y + 44, w - 32,
        apT("hud.no_seed.how") .. "\n" .. apT("hud.no_seed.solo"))
end

local function drawGoalCard(x, y, w, h)
    card(x, y, w, h)
    label(x + 16, y + 10, w - 32, "dash.goal.title")
    local goal = apGoalText()
    if goal == nil then
        text(12, x + 16, y + 36, w - 32, "dim", apT("dash.goal.unknown"))
        return
    end
    local font = ui.fittingFont({ 18, 12 }, w - 32, goal.headline)
    text(font, x + 16, y + (font == 18 and 32 or 36), w - 32, goal.reached and "good" or "title", goal.headline)
    local lineY = y + 60
    for _, line in ipairs(goal.lines) do
        text(9, x + 16, lineY, w - 32, line.tone, line.text)
        lineY = lineY + 14
    end
    if _G.apAdvancedEditionOff and apAdvancedEditionOff() then
        text(9, x + 16, lineY, w - 32, "warn", apT("hud.advanced_off"))
    end
    bar(x + 16, y + h - 18, w - 32, 6, goal.total > 0 and goal.done / goal.total or 0,
        goal.reached and "good" or "border")
end

local function drawChecksCard(x, y, w, h, book)
    card(x, y, w, h)
    label(x + 16, y + 10, w - 32, "dash.checks.title")
    if book.total == 0 then
        text(12, x + 16, y + 34, w - 32, "dim", apT("hud.not_connected"))
        return
    end
    local done = book.done >= book.total
    text(24, x + 16, y + 26, w - 140, done and "good" or "text",
        apT("dash.checks.count", { done = book.done, total = book.total }))
    textRight(12, x + w - 16, y + 32, 120, "dim",
        apT("dash.percent", { n = math.floor(100 * book.done / book.total) }))
    bar(x + 16, y + 64, w - 32, 6, book.done / book.total, done and "good" or "border")
    local notes = {}
    local waiting = _G.apPendingCheckCount and apPendingCheckCount() or 0
    if waiting > 0 then notes[#notes + 1] = apT("hud.checks_waiting", { n = waiting }) end
    local online = _G.apNetState and _G.apNetState.connected
    if not online and not _G.apSoloEnabled then notes[#notes + 1] = apT("hud.link_lost") end
    if #notes > 0 then
        text(9, x + 16, y + 76, w - 32, "warn", table.concat(notes, "   "))
    end
end

local function drawTile(x, y, w, h, key, value, sub, tone)
    card(x, y, w, h)
    label(x + 12, y + 10, w - 24, key)
    local font = ui.fittingFont({ 24, 18, 13 }, w - 24, value)
    text(font, x + 12, y + 30 + math.floor((24 - font) / 2), w - 24, tone or "text", value)
    if sub then
        text(9, x + 12, y + h - 22, w - 24, "dim", sub)
    end
end

local function drawCategoriesCard(x, y, w, h, book)
    card(x, y, w, h)
    label(x + 16, y + 10, w - 32, "dash.bycat.title")
    local shown = {}
    for _, name in ipairs(CATEGORIES) do
        if book.byCategory[name].total > 0 then shown[#shown + 1] = name end
    end
    if #shown == 0 then
        text(10, x + 16, y + 32, w - 32, "dim", apT("dash.checks.none"))
        return
    end
    local perColumn = math.ceil(#shown / 2)
    local colW = math.floor((w - 32 - 24) / 2)
    local rowH = math.floor((h - 34) / math.max(1, perColumn))
    for index, name in ipairs(shown) do
        local entry = book.byCategory[name]
        local col = (index - 1) // perColumn
        local rx = x + 16 + col * (colW + 24)
        local ry = y + 30 + ((index - 1) % perColumn) * rowH
        local complete = entry.done >= entry.total
        local count = apT("dash.fraction", { done = entry.done, total = entry.total })
        local countW = width(9, count)
        -- A click opens that category on the Checks page.
        local area = { x = rx - 4, y = ry - 3, w = colW + 8, h = math.min(rowH, 24) }
        state.areas["go:" .. index] = area
        if hovered(area) then rect(area.x, area.y, area.w, area.h, "hover") end
        text(9, rx, ry, colW - countW - 8, complete and "good" or "text", apT(CATEGORY_TITLE[name]))
        textRight(9, rx + colW, ry, countW, complete and "good" or "dim", count)
        bar(rx, ry + 14, colW, 3, entry.done / entry.total, complete and "good" or "border")
    end
end

local function drawLinksCard(x, y, w, h)
    card(x, y, w, h)
    label(x + 16, y + 10, w - 32, "dash.links.title")
    local seed = _G.apSeedSummary and apSeedSummary() or nil
    local links = {}
    if seed then
        if seed.links.death then links[#links + 1] = "DeathLink" end
        if seed.links.energy then links[#links + 1] = "EnergyLink" end
        if seed.links.trap then links[#links + 1] = "TrapLink" end
    end
    if #links == 0 then
        text(10, x + 16, y + 34, w - 32, "dim", apT("dash.links.none"))
        return
    end
    -- Every link the seed has gets its chip: when the pool's long label leaves no room, it drops the word fuel.
    local function labels(short)
        local out = {}
        for index, name in ipairs(links) do
            if name == "EnergyLink" then
                -- The shared pool, in fuel like the mod gives it; the short label keeps the figure.
                local fuel = _G.apEnergyLinkPoolFuel and apEnergyLinkPoolFuel() or nil
                name = apT(short and "dash.links.energy_short" or "dash.links.energy",
                           { n = fuel ~= nil and tostring(fuel) or "?" })
            elseif name == "DeathLink" and not _G.apDeathLink.enabled then
                name = apT("dash.links.death_off")
            end
            out[index] = name
        end
        return out
    end
    local function fits(names)
        local total = 0
        for _, name in ipairs(names) do total = total + width(10, name) + 28 end
        return total - 8 <= w - 32
    end
    local names = labels(false)
    if not fits(names) then names = labels(true) end
    local chipX = x + 16
    for index, linkName in ipairs(links) do
        local death = linkName == "DeathLink"
        local active = not death or _G.apDeathLink.enabled
        local name = names[index]
        local chipW = width(10, name) + 20
        if chipX + chipW > x + w - 16 then break end
        local toggled = death and _G.apDeathLink.toggle ~= false
        if toggled then
            local area = { x = chipX, y = y + 32, w = chipW, h = 22 }
            state.areas["deathlink"] = area
            if hovered(area) then
                textRight(9, x + w - 16, y + 12, w - 120, "dim", apT("dash.links.toggle"))
            end
        end
        rect(chipX, y + 32, chipW, 22, toggled and hovered(state.areas["deathlink"]) and "hover" or "faint")
        rect(chipX, y + 32, 3, 22, active and "good" or "border")
        text(10, chipX + 11, y + 36, chipW - 14, active and "text" or "dim", name)
        chipX = chipX + chipW + 8
    end
end

-- What the seed's run options mean for the run in progress; empty when the seed uses none of them.
local function runLines()
    local lines = {}
    if not inRun() then
        return { { key = "dash.need_run", tone = "dim" } }
    end
    local option = function(name) return tonumber(_G.apSeedOption and apSeedOption(name) or 0) or 0 end
    local waiting = _G.apOwedCrewCount and apOwedCrewCount() or 0
    if waiting > 0 then
        lines[#lines + 1] = { key = "dash.run.crew_waiting", params = { n = waiting }, tone = "warn" }
    end
    if _G.apDeathLinkCrewLink and apDeathLinkCrewLink() and _G.apDeathLink.enabled then
        if _G.apDeathLinkOldServer and apDeathLinkOldServer() then
            lines[#lines + 1] = { key = "dash.run.crew_link.old", tone = "warn" }
        else
            local aboard = _G.apCrewLinkAboard and apCrewLinkAboard() or {}
            if #aboard > 0 then
                lines[#lines + 1] = { key = "dash.run.crew_link", params = { names = table.concat(aboard, ", ") },
                                      tone = "text" }
            else
                lines[#lines + 1] = { key = "dash.run.crew_link.none", tone = "dim" }
            end
        end
    end
    local status = hasSeed() and _G.apCombatStatus and apCombatStatus() or nil
    if status and status.total > 0 then
        local key = status.nextSends and "dash.run.fights.next" or "dash.run.fights"
        lines[#lines + 1] = { key = key, params = { n = status.won, left = status.left },
                              tone = status.nextSends and "good" or "text" }
    end
    if option("run_start_scrap") > 0 and _G.apRunStartScrap then
        lines[#lines + 1] = { key = "dash.run.scrap", params = { n = apRunStartScrap() }, tone = "text" }
    end
    -- Each option only does something with the seed setting it relies on: say nothing rather than promise.
    local capsActive = not _G.apSystemCapsActive or apSystemCapsActive()
    local blueprintsActive = not _G.apSystemBlueprintsActive or apSystemBlueprintsActive()
    if option("free_upgrades") > 0 and capsActive then
        lines[#lines + 1] = { key = "dash.run.free_upgrades", tone = "dim" }
    end
    local install = blueprintsActive and option("system_install") or 0
    if install == 1 then
        lines[#lines + 1] = { key = "dash.run.install.start", tone = "dim" }
    elseif install == 2 then
        lines[#lines + 1] = { key = "dash.run.install.now", tone = "dim" }
    end
    return lines
end

-- A line too wide for the card wraps onto a second one (translations run longer than English).
local function runLineHeight(line, w)
    return width(10, apT(line.key, line.params)) > w - 32 and 34 or 20
end

local function runCardHeight(lines, w)
    local h = 40
    for _, line in ipairs(lines) do
        h = h + runLineHeight(line, w)
    end
    return h
end

local function drawRunCard(x, y, w, h, lines)
    card(x, y, w, h)
    label(x + 16, y + 10, w - 32, "dash.run.title")
    local lineY = y + 32
    for _, line in ipairs(lines) do
        Graphics.CSurface.GL_SetColor(color(line.tone))
        Graphics.freetype.easy_printAutoNewlines(10, x + 16, lineY, w - 32, apT(line.key, line.params))
        lineY = lineY + runLineHeight(line, w)
    end
end

-- Archipelago's item classes: progression green, useful blue, trap red, filler grey.
local CLASS_TONE = { p = "good", u = "useful", t = "bad", f = "dim" }
local function classTone(entry)
    return CLASS_TONE[entry.class] or "text"
end

-- What the colours mean, right of the journal's title when it fits.
local function drawClassLegend(right, y, room)
    local words, total = {}, 0
    for _, pair in ipairs({ { "p", "dash.class.p" }, { "u", "dash.class.u" }, { "t", "dash.class.t" },
                            { "f", "dash.class.f" } }) do
        local word = apT(pair[2])
        words[#words + 1] = { code = pair[1], word = word, w = width(9, word) }
        total = total + words[#words].w + (#words > 1 and 10 or 0)
    end
    if total > room then
        return
    end
    for index = #words, 1, -1 do
        local entry = words[index]
        textRight(9, right, y, entry.w, CLASS_TONE[entry.code], entry.word)
        right = right - entry.w - 10
    end
end

local function drawRecentCard(x, y, w, h)
    card(x, y, w, h)
    label(x + 16, y + 10, w - 32, "dash.recent.title")
    local history = _G.apReceivedHistory or {}
    if #history == 0 then
        Graphics.CSurface.GL_SetColor(color("dim"))
        Graphics.freetype.easy_printAutoNewlines(10, x + 16, y + 34, w - 32, apT("dash.recent.none"))
        return
    end
    local lineY = y + 32
    for i = 1, #history do
        if lineY + 16 > y + h - 8 then break end
        local entry = history[i]
        local senderW = 0
        if entry.sender and entry.sender ~= "" then
            local sender = apT("dash.recent.from", { sender = entry.sender })
            senderW = math.min(width(9, sender), math.floor((w - 32) * 0.4))
            textRight(9, x + w - 16, lineY + 2, senderW, "dim", sender)
        end
        text(10, x + 16, lineY, w - 40 - senderW, classTone(entry), entry.item)
        lineY = lineY + 20
    end
end

local function drawHintCard(x, y, w, h)
    card(x, y, w, h)
    label(x + 16, y + 10, w - 32, "hud.hints")
    local hints = _G.apHintsForDisplay and apHintsForDisplay(1) or {}
    Graphics.CSurface.GL_SetColor(color(#hints > 0 and "text" or "dim"))
    Graphics.freetype.easy_printAutoNewlines(10, x + 16, y + 32, w - 32,
        #hints > 0 and apHintLine(hints[1]) or apT("dash.hints.none"))
end

local function drawOverview(x, y, w, h)
    local left = math.floor(w * 0.58)
    local right = w - left - PAD
    local rx = x + left + PAD
    local book = checkBook()

    local goalH, checksH, tileH = 118, 96, 96
    if hasSeed() then
        drawGoalCard(x, y, left, goalH)
    else
        card(x, y, left, goalH)
        drawNoSeed(x, y, left)
    end
    drawChecksCard(x, y + goalH + GAP, left, checksH, book)
    local catY = y + goalH + GAP + checksH + GAP
    local tileY = y + h - tileH
    drawCategoriesCard(x, catY, left, tileY - GAP - catY, book)
    local tileW = math.floor((left - GAP * 3) / 4)
    local _, openLayouts, totalLayouts = shipRows()
    local _, unlockedSystems, reactor = systemRows()
    local systemsTotal = #(((_G.apGameData or {}).systems) or {})
    drawTile(x, tileY, tileW, tileH, "dash.tile.ships",
        apT("dash.fraction", { done = openLayouts, total = totalLayouts }), nil)
    drawTile(x + (tileW + GAP), tileY, tileW, tileH, "dash.tile.systems",
        apT("dash.fraction", { done = unlockedSystems, total = systemsTotal }), nil)
    drawTile(x + (tileW + GAP) * 2, tileY, tileW, tileH, "dash.tile.starts",
        apT("dash.plus", { n = startLevels() + reactor }),
        reactor > 0 and apT("dash.tile.reactor", { n = reactor }) or nil, "good")
    local archives = _G.apGoalArchives and apGoalArchives() or nil
    if archives ~= nil then
        drawTile(x + (tileW + GAP) * 3, tileY, tileW, tileH, "dash.tile.archives",
            apT("dash.fraction", { done = math.min(archives, _G.apReceivedArchives and apReceivedArchives() or 0),
                                   total = archives }), nil)
    else
        local hintCount = #(_G.apHintsForDisplay and apHintsForDisplay(999) or {})
        drawTile(x + (tileW + GAP) * 3, tileY, tileW, tileH, "dash.tile.hints", tostring(hintCount), nil)
    end

    drawLinksCard(rx, y, right, 70)
    local hintH = 110
    local lines = runLines()
    local runH = #lines > 0 and runCardHeight(lines, right) or 0
    if runH > 0 then
        drawRunCard(rx, y + 70 + GAP, right, runH, lines)
        runH = runH + GAP
    end
    drawRecentCard(rx, y + 70 + GAP + runH, right, h - 70 - GAP - runH - hintH - GAP)
    drawHintCard(rx, y + h - hintH, right, hintH)
end

-- Below this height the name and the checks left would be drawn over each other.
local SHIP_CARD_MIN_H = 74

-- sector_locks: the passes each layout holds, out of the two it can get, under its picture ("Type A: 1/2").
local function sectorPasses()
    local locks = _G.apSeedOption and apSeedOption("sector_locks")
    if locks ~= 1 and locks ~= true then
        return nil
    end
    return ((_G.apInventory or {}).passes) or {}
end

local function drawShipCard(row, cx, cy, cardW, cardH)
    local any = row.playable
    local spent = row.remaining == 0
    card(cx, cy, cardW, cardH, nil, any and not spent and "good" or nil)
    -- Each layout as the ship list shows it: in colour once unlocked, faded until then.
    local miniGap = 6
    local miniH = cardH - 30
    local miniW = math.min(math.floor(miniH * 191 / 121), math.floor((cardW * 0.6 - miniGap * 2) / 3))
    miniH = math.floor(miniW * 121 / 191)
    local minisW = #row.layouts * miniW + (#row.layouts - 1) * miniGap
    local textW = cardW - minisW - 40
    -- The race goes under the name, or after it when the cards are too short for one more line.
    local roomy = cardH >= 64
    local label = (row.species and not roomy) and apT("dash.ships.species", { ship = row.label, species = row.species })
        or row.label
    text(12, cx + 16, cy + 10, textW, any and not spent and "text" or "dim", label)
    if row.species and roomy then
        text(9, cx + 16, cy + 28, textW, "dim", row.species)
    end
    local remaining = row.remaining > 0 and apT("dash.ships.remaining", { n = row.remaining })
        or apT("dash.ships.clear")
    text(9, cx + 16, cy + cardH - 22, textW, "dim", remaining)
    local passes = sectorPasses()
    -- Under Multiverse the race takes that line: the "Type A: 1/2" under each picture says enough on its own.
    if passes ~= nil and not (row.species and roomy) then
        text(9, cx + 16, cy + 30, textW, any and "text" or "dim", apT("dash.ships.passes"))
    elseif row.victoryCounts then
        -- A ship to pick for the goal: one of its layouts has not won yet. Under Multiverse, after the race.
        local vx = cx + 16
        if row.species and roomy then
            vx = vx + math.min(width(9, row.species), textW) + 14
        end
        if vx < cx + 16 + textW - 24 then
            text(9, vx, cy + (row.species and roomy and 28 or 30), cx + 16 + textW - vx, "good",
                apT("dash.ships.victory_counts"))
        end
    end
    local mx = cx + cardW - 12 - minisW
    local my = cy + math.floor((cardH - miniH - 18) / 2)
    for _, layout in ipairs(row.layouts) do
        if not ui.shipMini(layout.name, mx, my, miniW, miniH, layout.unlocked and (spent and 0.5 or 1) or 0.3) then
            rect(mx, my, miniW, miniH, layout.unlocked and "faint" or "card")
        end
        rect(mx, my + miniH + 2, miniW, 3, layout.unlocked and "good" or "faint")
        local typeLabel = passes == nil and apT("dash.ships.type", { letter = layout.letter })
            or apT("dash.ships.type.passes", { letter = layout.letter, n = math.min(2, passes[layout.name] or 0) })
        if layout.waiting then
            typeLabel = apT("dash.ships.needs_a", { letter = layout.letter })
        end
        textCenter(9, mx + miniW / 2, my + miniH + 7, miniW,
            layout.waiting and "warn" or (layout.unlocked and "text" or "dim"), typeLabel)
        mx = mx + miniW + miniGap
    end
end

-- Unset until the player picks: on from the hangar, where the question is which ship to fly next.
local function unlockedOnly()
    if state.unlockedOnly ~= nil then
        return state.unlockedOnly
    end
    return inHangar()
end

local function toggleUnlockedOnly()
    state.unlockedOnly = not unlockedOnly()
    state.scroll.ships = 0
end

-- What can be flown with the most checks left comes first, and what has none left goes to the very end.
local function rankedRows(rows)
    local rank = function(row)
        if row.remaining == 0 then return 3 end
        return row.playable and 1 or 2
    end
    local kept = {}
    for index, row in ipairs(rows) do
        row.order = index
        if row.playable or not unlockedOnly() then kept[#kept + 1] = row end
    end
    table.sort(kept, function(a, b)
        if rank(a) ~= rank(b) then return rank(a) < rank(b) end
        if a.remaining ~= b.remaining then return a.remaining > b.remaining end
        return a.order < b.order
    end)
    return kept
end

local function drawFilterButton(x, y, w)
    local caption = apT("dash.ships.filter")
    local buttonW = width(10, caption) + 34
    local area = { x = x + w - buttonW, y = y - 2, w = buttonW, h = 22 }
    state.areas["filter:1"] = area
    local on = unlockedOnly()
    rect(area.x, area.y, area.w, area.h, hovered(area) and "hover" or "faint")
    outline(area.x + 7, area.y + 5, 12, 12, "border", 1)
    if on then rect(area.x + 10, area.y + 8, 6, 6, "good") end
    text(10, area.x + 26, area.y + 4, buttonW - 30, on and "text" or "dim", caption)
    return buttonW
end

local function drawShips(x, y, w, h)
    local rows, open, total = shipRows()
    rows = rankedRows(rows)
    local buttonW = drawFilterButton(x, y, w)
    text(12, x, y, w - buttonW - 12, "title", apT("dash.ships.header", { done = open, total = total }))
    local top = y + 30
    local columns = 2
    local lines = {}
    for index, row in ipairs(rows) do
        local line = math.floor((index - 1) / columns) + 1
        lines[line] = lines[line] or {}
        lines[line][#lines[line] + 1] = row
    end
    -- A seed with few ships keeps cards of a normal height at the top instead of stretching them, and one
    -- with many ships (Multiverse) scrolls instead of squeezing them.
    local fitH = math.floor((h - 30 - GAP * (#lines - 1)) / math.max(1, #lines))
    local cardH = math.max(SHIP_CARD_MIN_H, math.min(110, fitH))
    scrollList("ships", { x = x, y = top, w = w, h = y + h - top, gap = GAP }, lines, cardH + GAP, function(line, rx, ry, rw)
        local lineW = math.floor((rw - GAP) / columns)
        for column, row in ipairs(line) do
            drawShipCard(row, rx + (column - 1) * (lineW + GAP), ry, lineW, cardH)
        end
    end)
end

-- FTL's own system icons, green when the system can be used, grey when it is still locked.
local VANILLA_ICONS = {
    artillery = true, battery = true, cloaking = true, clonebay = true, doors = true, drones = true,
    engines = true, hacking = true, medbay = true, mind = true, oxygen = true, pilot = true,
    sensors = true, shields = true, teleporter = true, weapons = true,
}
-- The images are 64 pixels with a wide transparent margin: drawn at their own size, crisp.
local ICON_SIZE = 64
local iconTextures = {}

local function systemIcon(id, lit)
    if not VANILLA_ICONS[id] then
        return nil
    end
    local path = "icons/s_" .. id .. (lit and "_green1.png" or "_grey1.png")
    if iconTextures[path] == nil then
        local ok, texture = pcall(function() return Hyperspace.Resources:GetImageId(path) end)
        iconTextures[path] = (ok and texture) or false
    end
    return iconTextures[path] or nil
end

local function drawSystems(x, y, w, h)
    local rows, unlocked, reactor = systemRows()
    text(12, x, y, w - 260, "title", apT("dash.systems.header", { done = unlocked, total = #rows }))
    if reactor > 0 then
        textRight(10, x + w, y + 3, 250, "good", apT("dash.systems.reactor", { n = reactor }))
    end
    if not inRun() then
        textRight(10, x + w - 260, y + 3, 330, "dim", apT("dash.need_run"))
    end
    local top = y + 30
    local columns = 4
    local rowsCount = math.ceil(#rows / columns)
    local cardW = math.floor((w - GAP * (columns - 1)) / columns)
    local cardH = math.floor((h - 30 - GAP * (rowsCount - 1)) / math.max(1, rowsCount))
    for index, row in ipairs(rows) do
        local col = (index - 1) % columns
        local line = (index - 1) // columns
        local cx = x + col * (cardW + GAP)
        local cy = top + line * (cardH + GAP)
        local known = row.total ~= nil and row.total > 0
        local full = known and row.received >= row.total
        card(cx, cy, cardW, cardH, nil, (not row.locked) and (full and "good" or "border") or nil)
        local icon = systemIcon(row.id, not row.locked or row.aboard)
        local innerW = icon and cardW - 18 - ICON_SIZE or cardW - 26
        if icon then
            Graphics.CSurface.GL_BlitPixelImage(icon, cx + cardW - ICON_SIZE - 2,
                cy + math.floor((cardH - ICON_SIZE) / 2), ICON_SIZE, ICON_SIZE, 0, Graphics.GL_Color(1, 1, 1, 1), false)
        end
        text(10, cx + 14, cy + 10, innerW, row.locked and "dim" or "text", row.name)
        local status
        -- A system the ship starts with, or whose upgrades came before its blueprint, counts them like the others.
        local counted = row.aboard or row.received > 0
        if row.locked and counted and known then
            status = apT("dash.system.aboard", { received = row.received, total = row.total })
        elseif row.locked and counted then
            status = apT("dash.system.aboard", { received = row.received, total = "?" })
        elseif row.locked then
            status = apT("dash.system.locked")
        elseif full then
            status = apT("hud.system.max")
        elseif known then
            status = apT("hud.system.progress", { received = row.received, total = row.total })
        else
            status = apT("hud.system.received", { n = row.received })
        end
        text(9, cx + 14, cy + 28, innerW, row.locked and "dim" or (full and "good" or "dim"), status)
        if known and (not row.locked or counted) then
            local pipGap = 3
            local pipW = math.max(4, math.min(18, math.floor((innerW - 2 - pipGap * (row.total - 1)) / row.total)))
            for pip = 1, row.total do
                rect(cx + 14 + (pip - 1) * (pipW + pipGap), cy + 48, pipW, 8,
                    pip <= row.received and (full and "good" or "border") or "faint")
            end
        end
        if row.start > 0 then
            text(9, cx + 14, cy + cardH - 20, innerW, "good", apT("dash.system.start", { n = row.start }))
        end
    end
end

-- The Checks page draws a category as a grid: one row per ship (or system), one box per sector,
-- fight, level or achievement, green once done. Pointing at a box tells what it is and what it gave.
local function baseOf(ship)
    return (tostring(ship):gsub("_[23]$", ""))
end

local function flyingShip()
    if not inRun() then return nil end
    local ok, name = pcall(function() return Hyperspace.ships.player.myBlueprint.blueprintName end)
    return ok and name ~= nil and tostring(name) or nil
end

local function currentSector()
    local ok, level = pcall(function() return Hyperspace.App.world.starMap.worldLevel end)
    return ok and tonumber(level) and math.floor(level) + 1 or nil
end

local function shipLabel(ship, layout)
    local base = baseOf(ship)
    local label = _G.apShipLabel and apShipLabel(base) or base
    if not layout then return label end
    local variant = tostring(ship):match("_([23])$")
    return label .. " " .. (variant == "2" and "B" or variant == "3" and "C" or "A")
end

local achievementShip = nil
local function shipOfAchievement(id)
    if achievementShip == nil then
        achievementShip = {}
        for ship, list in pairs(((_G.apGameData or {}).shipAchievements) or {}) do
            for _, achievement in ipairs(list) do achievementShip[achievement] = ship end
        end
    end
    return achievementShip[id]
end

-- Where a check sits: its row (a ship, a system, or one row for the rest) and its box in that row.
local function placeOf(key, name, category)
    key = tostring(key)
    if category == "shop" then
        local owner, sector
        if _G.apShopSlotWhere then owner, sector = apShopSlotWhere(key) end
        local slot = tonumber(key:match("^shop:(%d+)$")) or 0
        local layout = owner ~= nil and (_G.apShopConfig or {}).per == "per_layout"
        return { row = owner or "any", ship = owner, layout = layout,
                 label = owner and shipLabel(owner, layout) or apT("dash.checks.any_ship"),
                 box = sector or slot, text = tostring(sector or slot), sector = sector }
    end
    local cruiser, sharedSector = key:match("^cruiser:([%u_]+):sector:(%d+)$")
    if cruiser then
        return { row = cruiser, ship = cruiser, label = shipLabel(cruiser),
                 box = tonumber(sharedSector), text = sharedSector }
    end
    cruiser = key:match("^cruiser:([%u_]+):victory$")
    if cruiser then
        return { row = cruiser, ship = cruiser, label = shipLabel(cruiser), box = 1,
                 text = apT("dash.cat.victory"), named = true }
    end
    local layout, sector = key:match("^([%u_%d]+):sector:(%d+)$")
    if layout then
        return { row = layout, ship = layout, layout = true, label = shipLabel(layout, true),
                 box = tonumber(sector), text = sector }
    end
    layout = key:match("^([%u_%d]+):victory$")
    if layout then
        local index = ({ ["2"] = 2, ["3"] = 3 })[layout:match("_([23])$") or ""] or 1
        local base = baseOf(layout)
        return { row = base, ship = base, label = shipLabel(base), box = index,
                 text = apT("dash.ships.type", { letter = string.char(64 + index) }), named = true }
    end
    local sship, sector, sfight = key:match("^([%u_%d]+):sfight:(%d+):(%d+)$")
    if sship ~= nil then
        local box = (tonumber(sector) - 1) * 5 + tonumber(sfight)
        return { row = sship, ship = sship, label = shipLabel(sship), box = box, text = sector .. "." .. sfight }
    end
    local ship, fight = key:match("^([%u_%d]+):fight:(%d+)$")
    if ship then
        return { row = ship, ship = ship, label = shipLabel(ship), box = tonumber(fight), text = fight }
    end
    local system
    ship, system = key:match("^([%u_%d]+):sys:(%a+)$")
    if ship then
        return { row = ship, ship = ship, label = shipLabel(ship), box = system, named = true,
                 text = _G.apSystemLabel and apSystemLabel(system) or system }
    end
    local level
    system, level = key:match("^sys:(%a+):?(%d*)$")
    if system then
        level = tonumber(level) or 1
        return { row = "sys:" .. system, label = _G.apSystemLabel and apSystemLabel(system) or system,
                 box = level, text = tostring(level) }
    end
    local achievement = key:match("^ach:(.+)$")
    if achievement then
        local owner = shipOfAchievement(achievement)
        local label = _G.apAchievementLabel and apAchievementLabel(achievement) or achievement
        if owner then
            return { row = owner, ship = owner, label = shipLabel(owner), box = label, text = label, named = true,
                     translated = true }
        end
        return { row = "~general", label = apT("dash.checks.general"), box = label, text = label, named = true,
                 translated = true }
    end
    local race = key:match("^crew:(.+)$")
    if race then
        local label = _G.apRaceLabel and apRaceLabel(race) or race
        return { row = "~crew", label = apT(CATEGORY_TITLE.crew), box = label, text = label, named = true,
                 translated = true }
    end
    return { row = "~" .. category, label = apT(CATEGORY_TITLE[category]), box = tostring(name),
             text = tostring(name), named = true }
end

local function checkRows(entry, category)
    local flying = flyingShip()
    local sector = currentSector()
    local rows, byId = {}, {}
    local function add(check, done)
        local place = placeOf(check.key, check.name, category)
        local row = byId[place.row]
        if row == nil then
            local current = flying ~= nil and (place.row == "any"
                or place.ship ~= nil and (place.ship == flying or (not place.layout and place.ship == baseOf(flying))))
            row = { id = place.row, label = place.label, ship = place.ship, current = current,
                    boxes = {}, byBox = {}, done = 0, total = 0, here = 0 }
            byId[place.row] = row
            rows[#rows + 1] = row
        end
        local box = row.byBox[place.box]
        if box == nil then
            box = { id = place.box, text = place.text, named = place.named, checks = {}, done = 0, total = 0,
                    here = place.sector ~= nil and place.sector == sector }
            row.byBox[place.box] = box
            row.boxes[#row.boxes + 1] = box
        end
        -- The grid already shows the ship and the sector: the name alone says the rest. A named box (an
        -- achievement, a race) speaks the game's language, not the seed's English location name.
        local name = place.translated and place.text or check.raw or check.name
        box.checks[#box.checks + 1] = { key = check.key, name = name, done = done }
        if not done and _G.apInLogic and apInLogic(check.key) then
            box.inLogic = true
        end
        box.total, row.total = box.total + 1, row.total + 1
        if done then
            box.done, row.done = box.done + 1, row.done + 1
        elseif box.here and row.current then
            row.here = row.here + 1
        end
    end
    for _, check in ipairs(entry.remaining) do add(check, false) end
    for _, check in ipairs(entry.sent) do add(check, true) end
    for _, row in ipairs(rows) do
        table.sort(row.boxes, function(a, b)
            if type(a.id) == type(b.id) then return a.id < b.id end
            return type(a.id) == "number"
        end)
    end
    -- The ship flown first, then what counts on any ship, then the other ships: the same order in every language.
    local function rank(row)
        return row.current and 0 or (row.ship == nil and 1 or 2)
    end
    table.sort(rows, function(a, b)
        if rank(a) ~= rank(b) then return rank(a) < rank(b) end
        local aLeft, bLeft = a.done < a.total, b.done < b.total
        if aLeft ~= bLeft then return aLeft end
        return a.label < b.label
    end)
    return rows, flying
end

-- What a check done gave, as the server answered the scout: "Glaive Beam for Axel".
local function contentOf(key)
    local found
    if tostring(key):sub(1, 5) == "shop:" then
        found = _G.apShopSlotContent and apShopSlotContent(key)
    else
        found = _G.apNetScoutedItem and apNetScoutedItem(key)
    end
    if found == nil or found.item == nil then return nil end
    local own = _G.apOwnSlotName and apOwnSlotName() or nil
    local receiver = found.slot ~= nil and tostring(found.slot) or nil
    if found.mine or receiver == nil or receiver == "" or (own ~= nil and receiver == tostring(own)) then
        return tostring(found.item)
    end
    return apT("dash.checks.gave", { item = tostring(found.item), slot = receiver })
end

local BOX_W, BOX_H, BOX_GAP = 26, 22, 4
local LINE_H = BOX_H + 8

local function boxWidth(box)
    if not box.named then return BOX_W end
    return math.min(240, width(9, box.text) + 16)
end

-- A row too long for the panel goes on as many lines as it needs, its name on the first one.
local function gridLines(rows, boxesW)
    local lines = {}
    for _, row in ipairs(rows) do
        local line = { row = row, first = true, boxes = {} }
        local used = 0
        for _, box in ipairs(row.boxes) do
            local bw = boxWidth(box)
            if #line.boxes > 0 and used + bw > boxesW then
                lines[#lines + 1] = line
                line = { row = row, first = false, boxes = {} }
                used = 0
            end
            line.boxes[#line.boxes + 1] = box
            used = used + bw + BOX_GAP
        end
        lines[#lines + 1] = line
    end
    return lines
end

local function drawBox(box, row, bx, by, bw)
    local complete = box.done >= box.total
    if complete then
        rect(bx, by, bw, BOX_H, "good")
    else
        rect(bx, by, bw, BOX_H, row.current and "faint" or "card")
        outline(bx, by, bw, BOX_H, row.current and "border" or "faint", 1)
        -- In logic: what the seed expects can be done with the items received so far.
        if box.inLogic then
            rect(bx, by, bw, 3, "useful")
        end
    end
    -- Several checks in one box (shop packages of a sector): one dot each, green once done.
    if box.total > 1 and box.total <= 6 and not complete then
        local dotsW = box.total * 3 + (box.total - 1) * 2
        for dot = 1, box.total do
            rect(bx + math.floor((bw - dotsW) / 2) + (dot - 1) * 5, by + BOX_H - 5, 3, 3,
                dot <= box.done and "good" or (row.current and "border" or "dim"))
        end
    end
    if box.here and row.current then
        outline(bx - 2, by - 2, bw + 4, BOX_H + 4, "warn", 2)
    end
    local area = { x = bx, y = by, w = bw, h = BOX_H }
    if hovered(area) then
        outline(bx, by, bw, BOX_H, "title", 1)
        state.pointed = box
    end
    local tone = complete and "window" or (row.current and "text" or "dim")
    textCenter(9, bx + bw / 2, by + (box.total > 1 and not complete and 3 or 5), bw - 4, tone, box.text)
end

local function drawShipBanner(x, y, w, rows, flying, category)
    local left, here, any = 0, 0, false
    for _, row in ipairs(rows) do
        if row.current then
            any = true
            left = left + row.total - row.done
            here = here + row.here
        end
    end
    local tone = left == 0 and "good" or "border"
    rect(x, y, w, 50, "faint")
    rect(x, y, 3, 50, tone)
    local layout = category == "sector" or (category == "shop" and (_G.apShopConfig or {}).per == "per_layout")
    text(9, x + 14, y + 7, w - 200, "dim", apT("dash.checks.ship", { ship = shipLabel(flying, layout) }))
    if not any or left == 0 then
        text(12, x + 14, y + 24, w - 28, "good", apT("dash.checks.ship_clear"))
        return
    end
    local count = apT("dash.checks.remaining", { n = left })
    text(18, x + 14, y + 22, w - 28, "text", count)
    if category == "shop" and here > 0 then
        text(10, x + 24 + width(18, count), y + 28, w - 60 - width(18, count), "warn",
            apT("dash.checks.ship_sector", { n = here }))
    end
end

local function drawPointed(x, y, w, complete)
    local box = state.pointed
    if box == nil then
        if complete then text(10, x, y, w, "good", apT("dash.checks.all_done")) end
        text(9, x, y + (complete and 18 or 0), w, "dim", apT("dash.checks.hover"))
        return
    end
    for index, check in ipairs(box.checks) do
        if index > 3 then
            text(9, x, y + 3 * 15, w, "dim", apT("dash.plus", { n = #box.checks - 3 }))
            break
        end
        local line = check.name
        local gave = check.done and contentOf(check.key) or nil
        if gave then line = line .. "  >  " .. gave end
        text(9, x, y + (index - 1) * 15, w, check.done and "good" or "text", line)
    end
end

-- First crew members get a card each, with the race's own sprite: facing down, first frame.
local SPRITE = 35
local crewTextures = {}

local function crewTexture(race)
    if crewTextures[race] == nil then
        local ok, texture = pcall(function()
            return Hyperspace.Resources:GetImageId("people/" .. race .. "_base.png")
        end)
        crewTextures[race] = (ok and texture and (texture.width or 0) >= SPRITE) and texture or false
    end
    return crewTextures[race] or nil
end

local function drawCrewCards(x, y, w, bottom, rows)
    local cards = {}
    for _, row in ipairs(rows) do
        for _, box in ipairs(row.boxes) do cards[#cards + 1] = box end
    end
    -- Multiverse's eighteen races fit on one screen in six narrower columns.
    local columns = #cards > 8 and 6 or 4
    local cardW = math.floor((w - GAP * (columns - 1)) / columns)
    local narrow = columns == 6
    local cardH = narrow and 106 or 128
    local lines = {}
    for index, box in ipairs(cards) do
        local line = lines[math.floor((index - 1) / columns) + 1] or {}
        line[#line + 1] = box
        lines[math.floor((index - 1) / columns) + 1] = line
    end
    scrollList("checks:crew", { x = x, y = y, w = w, h = bottom - y }, lines, cardH + GAP,
        function(line, rx, ry)
            for column, box in ipairs(line) do
                local cx = rx + (column - 1) * (cardW + GAP)
                local done = box.done >= box.total
                local area = { x = cx, y = ry, w = cardW, h = cardH }
                rect(cx, ry, cardW, cardH, hovered(area) and "hover" or "faint")
                rect(cx, ry + cardH - 3, cardW, 3, done and "good" or (box.inLogic and "useful" or "card"))
                if hovered(area) then state.pointed = box end
                local race = tostring(box.checks[1].key):match("^crew:(.+)$")
                local texture = race and crewTexture(race)
                -- Three times its size (twice in narrow cards, where big races would cover the name); the
                -- frame's empty border lets it overflow the card's top a little.
                local size = SPRITE * (narrow and 2 or 3)
                local sx = cx + math.floor((cardW - size) / 2)
                if texture then
                    Graphics.CSurface.GL_BlitImagePartial(texture, sx, narrow and ry - 6 or ry - 12, size, size,
                        0, SPRITE / texture.width, 0, SPRITE / texture.height,
                        done and 1 or 0.45, Graphics.GL_Color(1, 1, 1, 1), false)
                end
                ui.textCenterTwoLines(10, cx + cardW / 2, ry + cardH - 46, cardW - 12, 13,
                    done and "good" or "text", box.text)
                local status = done and (contentOf(box.checks[1].key) or apT("dash.crew.done"))
                    or apT("dash.crew.waiting")
                ui.textCenterTwoLines(9, cx + cardW / 2, ry + cardH - (narrow and 18 or 28), cardW - 12, 11,
                    done and "good" or "dim", status)
            end
        end)
end

-- Any image of the game, loaded once; false when missing, so a lookup is not retried every frame.
local images = {}
local function gameImage(path)
    if path == nil then return nil end
    if images[path] == nil then
        local ok, texture = pcall(function() return Hyperspace.Resources:GetImageId(path) end)
        images[path] = (ok and texture and (texture.width or 0) > 0) and texture or false
    end
    return images[path] or nil
end

local function blit(texture, x, y, w, h, alpha)
    Graphics.CSurface.GL_BlitImagePartial(texture, x, y, w, h, 0, 1, 0, 1, alpha, Graphics.GL_Color(1, 1, 1, 1), false)
end

local function pointable(box, area)
    if hovered(area) then
        state.pointed = box
        outline(area.x - 1, area.y - 1, area.w + 2, area.h + 2, "title", 1)
    end
end

-- Achievements as the game shows them: their icons, faded until done. One card per ship, the general ones
-- spread over as many full-width lines as they need.
local ICON = 48
local function achievementIcon(box)
    local id = tostring(box.checks[1].key):match("^ach:(.+)$")
    local path = id and (((_G.apGameData or {}).achievementImages or {})[id])
    return gameImage(path)
end

local function drawIcons(boxes, x, y)
    for index, box in ipairs(boxes) do
        local bx = x + (index - 1) * (ICON + 8)
        local done = box.done >= box.total
        local icon = achievementIcon(box)
        rect(bx, y, ICON, ICON, "card")
        if icon then
            blit(icon, bx, y, ICON, ICON, done and 1 or 0.3)
        else
            textCenter(12, bx + ICON / 2, y + 14, ICON - 4, done and "good" or "dim", "?")
        end
        rect(bx, y + ICON + 2, ICON, 3, done and "good" or "faint")
        pointable(box, { x = bx, y = y, w = ICON, h = ICON })
    end
end

local function drawAchievementCards(x, y, w, bottom, rows)
    local lineH = ICON + 44
    local perLine = math.max(1, math.floor((w - 24 + 8) / (ICON + 8)))
    local lines, pending = {}, {}
    local function flush()
        if #pending > 0 then lines[#lines + 1] = { cards = pending } end
        pending = {}
    end
    for _, row in ipairs(rows) do
        if row.ship == nil then
            flush()
            for start = 1, #row.boxes, perLine do
                local chunk = {}
                for index = start, math.min(#row.boxes, start + perLine - 1) do chunk[#chunk + 1] = row.boxes[index] end
                lines[#lines + 1] = { wide = { row = row, boxes = chunk, first = start == 1 } }
            end
        else
            pending[#pending + 1] = row
            if #pending == 3 then flush() end
        end
    end
    flush()
    local cardW = math.floor((w - GAP * 2) / 3)
    local function card(row, cx, ry, cw, boxes, first)
        -- A card spread over several lines stays one card: its next lines cover the gap above them.
        local top = first and ry or ry - GAP
        rect(cx, top, cw, ry + lineH - GAP - top, row.current and "hover" or "faint")
        if row.current then rect(cx, ry, 3, lineH - GAP, "border") end
        local complete = row.done >= row.total
        if first then
            text(10, cx + 12, ry + 6, cw - 70, row.current and "title" or (complete and "good" or "text"), row.label)
            textRight(9, cx + cw - 10, ry + 7, 56, complete and "good" or "dim",
                apT("dash.fraction", { done = row.done, total = row.total }))
        end
        drawIcons(boxes, cx + 12, ry + (first and 26 or 6))
    end
    scrollList("checks:achievement", { x = x, y = y, w = w, h = bottom - y }, lines, lineH, function(line, rx, ry, rw)
        if line.wide then
            card(line.wide.row, rx, ry, rw, line.wide.boxes, line.wide.first)
            return
        end
        for column, row in ipairs(line.cards) do
            card(row, rx + (column - 1) * (cardW + GAP), ry, cardW, row.boxes, true)
        end
    end)
end

-- Victories: one card per ship, each layout drawn as the ship list shows it, in colour once won.

local function drawVictoryCards(x, y, w, bottom, rows)
    local columns = 2
    local cardW = math.floor((w - GAP * (columns - 1)) / columns)
    local miniW = math.floor((cardW - 24 - 8 * 2) / 3)
    local miniH = math.floor(miniW * 121 / 191)
    local lineH = miniH + 66
    local lines = {}
    for index, row in ipairs(rows) do
        local line = lines[math.floor((index - 1) / columns) + 1] or {}
        line[#line + 1] = row
        lines[math.floor((index - 1) / columns) + 1] = line
    end
    local suffix = (_G.apGameData or {}).variantSuffix or { [0] = "", [1] = "_2", [2] = "_3" }
    scrollList("checks:victory", { x = x, y = y, w = w, h = bottom - y }, lines, lineH, function(line, rx, ry)
        for column, row in ipairs(line) do
            local cx = rx + (column - 1) * (cardW + GAP)
            local complete = row.done >= row.total
            rect(cx, ry, cardW, lineH - GAP, row.current and "hover" or "faint")
            if row.current then rect(cx, ry, 3, lineH - GAP, "border") end
            text(10, cx + 12, ry + 6, cardW - 24, row.current and "title" or (complete and "good" or "text"), row.label)
            for index, box in ipairs(row.boxes) do
                local mx = cx + 12 + (index - 1) * (miniW + 8)
                local my = ry + 26
                local done = box.done >= box.total
                if not ui.shipMini(tostring(row.ship) .. (suffix[(box.id or 1) - 1] or ""), mx, my, miniW, miniH,
                        done and 1 or 0.45) then
                    rect(mx, my, miniW, miniH, "card")
                end
                rect(mx, my + miniH + 2, miniW, 3, done and "good" or "faint")
                textCenter(9, mx + miniW / 2, my + miniH + 8, miniW, done and "good" or "dim", box.text)
                pointable(box, { x = mx, y = my, w = miniW, h = miniH })
            end
        end
    end)
end

local function drawChecks(x, y, w, h)
    local book = checkBook()
    state.pointed = nil
    if book.total == 0 then
        text(12, x, y, w, "dim", apT("dash.checks.none"))
        return
    end
    local listW = 236
    local rowH = 46
    local shown = {}
    for _, name in ipairs(CATEGORIES) do
        if book.byCategory[name].total > 0 then shown[#shown + 1] = name end
    end
    if state.category > #shown then state.category = 1 end
    for index, name in ipairs(shown) do
        local entry = book.byCategory[name]
        local area = { x = x, y = y + (index - 1) * (rowH + 6), w = listW, h = rowH }
        state.areas["cat:" .. index] = area
        local selected = index == state.category
        card(area.x, area.y, area.w, area.h, (selected or hovered(area)) and "hover" or "card", selected and "select" or nil)
        local complete = entry.done >= entry.total
        local count = apT("dash.fraction", { done = entry.done, total = entry.total })
        local countW = width(10, count)
        text(10, area.x + 14, area.y + 8, listW - 34 - countW, complete and "good" or "text",
            apT(CATEGORY_TITLE[name]))
        textRight(10, area.x + listW - 12, area.y + 8, countW, complete and "good" or "dim", count)
        bar(area.x + 14, area.y + rowH - 14, listW - 28, 5, entry.done / entry.total,
            complete and "good" or "border")
    end

    local category = shown[state.category]
    local px = x + listW + PAD
    local pw = w - listW - PAD
    local current = book.byCategory[category]
    card(px, y, pw, h)
    text(12, px + 16, y + 12, pw - 180, "title", apT(CATEGORY_TITLE[category]))
    textRight(10, px + pw - 16, y + 15, 170, current.done >= current.total and "good" or "dim",
        apT("dash.checks.remaining", { n = #current.remaining }))

    local rows, flying = checkRows(current, category)
    local top = y + 42
    local shipBound = false
    for _, row in ipairs(rows) do shipBound = shipBound or row.ship ~= nil end
    if flying and shipBound then
        drawShipBanner(px + 16, top, pw - 32, rows, flying, category)
        top = top + 62
    end
    local detailH = 52
    local CARDS = { crew = drawCrewCards, achievement = drawAchievementCards, victory = drawVictoryCards }
    if CARDS[category] then
        rect(px + 16, y + h - detailH - 6, pw - 32, 1, "faint")
        CARDS[category](px + 16, top, pw - 32, y + h - detailH - 12, rows)
        drawPointed(px + 16, y + h - detailH, pw - 32, current.done >= current.total)
        return
    end
    local labelW = 180
    local fractionW = 56
    local boxesW = pw - 32 - labelW - fractionW
    local lines = gridLines(rows, boxesW)
    rect(px + 16, y + h - detailH - 6, pw - 32, 1, "faint")
    scrollList("checks:" .. category, { x = px + 16, y = top, w = pw - 32, h = y + h - detailH - 12 - top },
        lines, LINE_H, function(line, rx, ry, rw)
            local row = line.row
            local complete = row.done >= row.total
            if line.first then
                if row.current then rect(rx, ry, 3, BOX_H, "border") end
                text(10, rx + 10, ry + 4, labelW - 16, row.current and "title" or (complete and "good" or "text"),
                    row.label)
                textRight(9, rx + rw, ry + 5, fractionW - 6, complete and "good" or "dim",
                    apT("dash.fraction", { done = row.done, total = row.total }))
            end
            local bx = rx + labelW
            for _, box in ipairs(line.boxes) do
                local bw = boxWidth(box)
                drawBox(box, row, bx, ry, bw)
                bx = bx + bw + BOX_GAP
            end
        end)
    drawPointed(px + 16, y + h - detailH, pw - 32, current.done >= current.total)
end

local function drawJournal(x, y, w, h)
    local colW = math.floor((w - PAD) / 2)
    card(x, y, colW, h)
    text(12, x + 16, y + 12, colW - 32, "title", apT("dash.journal.items"))
    drawClassLegend(x + colW - 16, y + 15, colW - 48 - width(12, apT("dash.journal.items")))
    local history = _G.apReceivedHistory or {}
    if #history == 0 then
        Graphics.CSurface.GL_SetColor(color("dim"))
        Graphics.freetype.easy_printAutoNewlines(10, x + 16, y + 44, colW - 32, apT("dash.recent.none"))
    else
        -- A bundle lists what it brought, one line each, under its own name.
        local rows = {}
        local descriptors = (_G.apContractState or {}).itemDescriptors or {}
        -- This session, then what came while away, then before; no heading if this session brought nothing.
        local groups = { live = {}, away = {}, earlier = {} }
        for _, entry in ipairs(history) do
            local this = entry.session ~= sessionNo and "earlier" or (entry.away and "away" or "live")
            table.insert(groups[this], entry)
        end
        local ordered = {}
        local headed = #groups.live + #groups.away > 0
        local HEADINGS = { live = "dash.journal.live", away = "dash.journal.away", earlier = "dash.journal.earlier" }
        for _, name in ipairs({ "live", "away", "earlier" }) do
            if headed and #groups[name] > 0 then
                ordered[#ordered + 1] = { heading = apT(HEADINGS[name]) }
            end
            for _, entry in ipairs(groups[name]) do ordered[#ordered + 1] = entry end
        end
        for _, entry in ipairs(ordered) do
            rows[#rows + 1] = entry
            local descriptor = not entry.heading and descriptors[entry.item] or nil
            if descriptor and descriptor.k == "bundle" then
                for _, name in ipairs(descriptor.names or descriptor.bps or {}) do
                    rows[#rows + 1] = { member = tostring(name) }
                end
            end
        end
        scrollList("journal:items", { x = x + 16, y = y + 44, w = colW - 32, h = h - 56 }, rows, 20,
            function(entry, rx, ry, rw)
                if entry.heading then
                    text(9, rx, ry + 4, rw, "title", ui.upper(entry.heading))
                    return
                end
                if entry.member then
                    rect(rx + 6, ry + 7, 4, 4, "faint")
                    text(9, rx + 18, ry + 2, rw - 18, "dim", entry.member)
                    return
                end
                local senderW = 0
                if entry.sender and entry.sender ~= "" then
                    local sender = apT("dash.recent.from", { sender = entry.sender })
                    senderW = math.min(width(9, sender), math.floor(rw * 0.4))
                    textRight(9, rx + rw, ry + 2, senderW, "dim", sender)
                end
                text(10, rx, ry, rw - senderW - 8, classTone(entry), entry.item)
            end)
    end

    local hx = x + colW + PAD
    card(hx, y, colW, h)
    text(12, hx + 16, y + 12, colW - 32, "title", apT("hud.hints"))
    local hints = _G.apHintsForDisplay and apHintsForDisplay(200) or {}
    if #hints == 0 then
        Graphics.CSurface.GL_SetColor(color("dim"))
        Graphics.freetype.easy_printAutoNewlines(10, hx + 16, y + 44, colW - 32, apT("dash.hints.none"))
    else
        -- Location and item names are long: each hint gets two lines rather than an ellipsis.
        scrollList("journal:hints", { x = hx + 16, y = y + 44, w = colW - 32, h = h - 56 }, hints, 34,
            function(hint, rx, ry, rw)
                ui.wrapped(10, rx, ry, rw, "text", apHintLine(hint))
            end)
    end
end

-- The text client: what to send on top, the server's lines below, newest first like the journal.
local function drawChat(x, y, w, h)
    card(x, y, w, 44)
    local typed = state.chatInput
    local shown = typed ~= "" and typed or apT("chat.placeholder")
    rect(x + 12, y + 10, w - 24, 24, "window")
    rect(x + 12, y + 32, w - 24, 2, "border")
    -- The end of a long line stays in view, where the cursor is.
    local room = w - 48
    local visible = shown
    while typed ~= "" and #visible > 1 and width(10, visible .. "_") > room do
        visible = visible:gsub("^[%z\1-\127\192-\255][\128-\191]*", "", 1)
    end
    text(10, x + 20, y + 15, room + 8, typed ~= "" and "text" or "dim", typed ~= "" and (visible .. "_") or visible)

    local listY = y + 44 + GAP
    local listH = h - 44 - GAP
    card(x, listY, w, listH)
    local lines = _G.apChatLines and apChatLines() or {}
    -- Long server lines wrap on words; the continuation is indented under its line.
    local rows = {}
    local room = w - 32 - 14
    for _, line in ipairs(lines) do
        local current, indent = "", ""
        for word in line.text:gmatch("%S+") do
            local candidate = current == "" and word or (current .. " " .. word)
            if current ~= "" and width(10, indent .. candidate) > room then
                rows[#rows + 1] = { text = indent .. current, tone = line.tone }
                current, indent = word, "    "
            else
                current = candidate
            end
        end
        rows[#rows + 1] = { text = indent .. current, tone = line.tone }
    end
    lines = rows
    if #lines == 0 then
        Graphics.CSurface.GL_SetColor(color("dim"))
        Graphics.freetype.easy_printAutoNewlines(10, x + 16, listY + 14, w - 32, apT("chat.empty"))
    else
        scrollList("chat", { x = x + 16, y = listY + 12, w = w - 32, h = listH - 24 }, lines, 20,
            function(line, rx, ry, rw)
                text(10, rx, ry, rw, line.tone or "text", line.text)
            end)
    end
    if _G.apChatMarkRead then apChatMarkRead() end
end

local DRAW_PAGE = {
    overview = drawOverview,
    ships = drawShips,
    systems = drawSystems,
    checks = drawChecks,
    journal = drawJournal,
    chat = drawChat,
}


local logoTexture = nil

local function logo()
    if logoTexture == nil then
        local ok, texture = pcall(function() return Hyperspace.Resources:GetImageId("ap_logo.png") end)
        logoTexture = (ok and texture) or false
    end
    return logoTexture or nil
end

-- The tab names leave out their page number: the footer says which keys turn the pages. Unread chat lines past 99
-- show as 99+, so the tab keeps its width.
local function tabTitle(index)
    local page = PAGES[index]
    local title = apT(PAGE_TITLE[page], { n = "" }):gsub("^%s+", "")
    local unread = page == "chat" and index ~= state.page and _G.apChatUnread and apChatUnread() or 0
    if unread > 99 then unread = "99+" end
    return unread ~= 0 and (title .. " (" .. unread .. ")") or title
end

-- The page buttons share the row under the frame's top edge, from the page's left edge to its right one, each
-- as wide as its name plus an equal part of what is left. The title has the tab on the top right to itself: the
-- logo and the name in a dark slot.
local TITLE_X = CONTENT.x + 4
local LOGO_SIZE = 34
local TITLE_H = 30
-- The tab is as wide as its slot plus the same room on both sides (TAB_PAD), then its slope.
local TAB_PAD = 20
local function titleArea()
    local w = LOGO_SIZE + 16 + width(ui.FONT_BUTTON, ui.upper(apT("hud.title")))
    return { x = TITLE_X, y = FRAME.y - 30, w = w, h = TITLE_H }
end

-- Where the tab's slope starts, from the frame's left edge.
local function tabSlope()
    local area = titleArea()
    return area.x + area.w + 4 + TAB_PAD - FRAME.x
end
-- A button shows its light exactly over its area; a slot's dark starts 4 pixels outside its area.
local BUTTONS_LEFT = CONTENT.x
local BUTTONS_RIGHT = CONTENT.x + CONTENT.w

local function tabLayout()
    local count = #PAGES
    local needs, total = {}, 0
    for index = 1, count do
        needs[index] = width(ui.FONT_BUTTON, ui.upper(tabTitle(index))) + 16
        total = total + needs[index]
    end
    local gaps = (TAB_GAP + 8) * (count - 1)
    local room = BUTTONS_RIGHT - BUTTONS_LEFT - gaps
    local extra = math.max(0, math.floor((room - total) / count))
    local scale = math.min(1, room / total)
    local tabs, x = {}, BUTTONS_LEFT
    for index = 1, count do
        local w = math.floor(needs[index] * scale) + extra
        if index == count then w = BUTTONS_RIGHT - x end
        tabs[index] = { x = x, w = w }
        x = x + w + TAB_GAP + 8
    end
    return tabs
end

-- FTL's buttons fill their corners: on the dark ground those are painted back with the ground.
local function groundButton(key, area, label, selected)
    ui.gameButton(key, area, label, selected)
    ui.buttonCorners(area, ground)
end

local function drawTab(index, tab, selected)
    local area = { x = tab.x, y = BUTTONS_Y, w = tab.w, h = BUTTON_H }
    state.areas["tab:" .. index] = area
    groundButton("dash.tab." .. index, area, tabTitle(index), selected)
end

-- Trapper's frame (dash_frame.png, a whole screen), turned over so its tab stands on the top left like the
-- game's Options window: the body cut in nine (its middle is empty) and stretched to FRAME, then the tab.
local FRAME_PICTURE = "dash_frame.png"
local function trapperFrame()
    local pic = ui.image(FRAME_PICTURE)
    if not (pic and pic.width == 1280 and pic.height == 720) then return false end
    -- sx, sy in the turned over picture, whose tab is on the left.
    local function part(sx, sy, sw, sh, dx, dy, dw, dh)
        ui.blitPart(pic, 1280 - sx - sw, sy, sw, sh, dx, dy, dw, dh, true, false)
    end
    local x, y, w, h, c = FRAME.x, FRAME.y, FRAME.w, FRAME.h, 40
    local right, bottom = x + w - c, y + h - c
    part(0, 50, c, c, x, y, c, c)
    part(1280 - c, 50, c, c, right, y, c, c)
    part(0, 720 - c, c, c, x, bottom, c, c)
    part(1280 - c, 720 - c, c, c, right, bottom, c, c)
    part(500, 50, 700, c, x + c, y, w - 2 * c, c)
    part(500, 720 - c, 700, c, x + c, bottom, w - 2 * c, c)
    part(0, 100, c, 500, x, y + c, c, h - 2 * c)
    part(1280 - c, 100, c, 500, right, y + c, c, h - 2 * c)
    -- The tab: its straight left side, a stretched flat top, then its slope (whose top starts 72 pixels in).
    local slope = tabSlope()
    part(0, 0, 100, 60, x, y - 50, 100, 60)
    part(100, 0, 200, 60, x + 100, y - 50, slope - 72 - 100, 60)
    part(300, 0, 130, 60, x + slope - 72, y - 50, 130, 60)
    return true
end

-- Under Multiverse the frame is the game's own window, blue, and its tab the Options window's own, on the left,
-- widened: left slope, a stretched middle, right slope.
local function gameFrame()
    local wx, wy = FRAME.x - 6, FRAME.y - 7
    local ww, wh = FRAME.w + 12, FRAME.y + FRAME.h - 2 - wy
    ui.gameWindow(wx, wy, ww, wh)
    local pic = ui.gamePicture("options")
    if not pic then return end
    -- The Options tab is lower than Trapper's: stretched to the same height (its light from FRAME.y - 38 down to
    -- the window's rim), its left side straight on the window's own, its slope on the right.
    local joins, lightTop = wy + 11, FRAME.y - 38
    local scale = (joins - lightTop) / 36
    local h = math.floor(47 * scale + 0.5)
    local top = joins - math.floor(46 * scale + 0.5)
    local rightPiece = FRAME.x + tabSlope() - 8
    ui.blitPart(pic, 100, 0, 40, 47, wx + 10, top, rightPiece - wx - 10, h)
    ui.blitPart(pic, 190, 0, 55, 47, rightPiece, top, 55, h)
end

-- The honeycomb ground under the page buttons, the page and the footer. Trapper's frame is empty inside and goes
-- over it, its rim covering the ground's edges; the game's window is filled, so the ground goes over it, inside
-- its rim.
-- The footer stands on a light band, the window's own colour, under the honeycomb, whose bottom corners are cut.
local FOOTER_BAND = 596
local function light(x, y, w, h)
    local pic = ui.gamePicture("options")
    if pic then ui.blitPart(pic, 100, 30, 1, 1, x, y, w, h) else rect(x, y, w, h, "game_light") end
end

local function footerBand()
    local left, right = INSIDE.x, INSIDE.x + INSIDE.w
    light(left - 2, FOOTER_BAND, INSIDE.w + 4, INSIDE.y + INSIDE.h - FOOTER_BAND + 2)
    for row = 0, 5 do
        local w = 6 - row
        light(left, FOOTER_BAND - 1 - row, w, 1)
        light(right - w, FOOTER_BAND - 1 - row, w, 1)
    end
end

local function drawFrame()
    if themeName() ~= "multiverse" then
        ground(FRAME.x + 10, FRAME.y + 14, FRAME.w - 20, FRAME.h - 30)
        footerBand()
        if trapperFrame() then return end
    end
    gameFrame()
    ground(INSIDE.x, INSIDE.y, INSIDE.w, FOOTER_BAND - INSIDE.y)
    footerBand()
end

-- CLOSE ends the footer row: a game button in its slot, as wide as its word.
local function closeArea()
    local w = width(ui.FONT_BUTTON, ui.upper(apT("dash.close"))) + 24
    return { x = BUTTONS_RIGHT + 8 - w, y = FOOTER_Y + 1, w = w, h = 24 }
end

local function drawClose()
    local area = closeArea()
    state.areas.close = area
    ui.gameSlot(area, true)
    ui.gameButton("dash.close", area, apT("dash.close"), false)
end

local function drawWindow()
    state.areas = {}
    loadJournal()
    ui.hideGameTooltip()
    -- Darker than the pause menu: the game's own top bar must not show around the tab.
    rect(0, 0, 1280, 720, "shade", 0.86)

    drawFrame()
    local title = titleArea()
    ui.gameSlot(title, true)
    if logo() then
        Graphics.CSurface.GL_BlitPixelImage(logo(), title.x + 2, title.y + (title.h - LOGO_SIZE) // 2, LOGO_SIZE,
            LOGO_SIZE, 0, Graphics.GL_Color(1, 1, 1, 1), false)
    end
    text(ui.FONT_BUTTON, title.x + 4 + LOGO_SIZE + 8, title.y + 6, title.w - LOGO_SIZE - 14, "game_light",
        ui.upper(apT("hud.title")))
    for index, tab in ipairs(tabLayout()) do
        drawTab(index, tab, index == state.page)
    end

    DRAW_PAGE[PAGES[state.page]](CONTENT.x, CONTENT.y, CONTENT.w, CONTENT.h)

    -- Footer, on the body under the panel: where the player stands and the keys.
    local status, tone = statusLine()
    local statusW = math.min(width(10, status) + 36, 300)
    -- The slot lines up with the well above and with CLOSE: the window's rim stays as wide on every side.
    local statusX = TITLE_X
    ui.gameSlot({ x = statusX, y = FOOTER_Y + 5, w = statusW, h = 16 }, true)
    if tone then rect(statusX + 8, FOOTER_Y + 9, 8, 8, tone) end
    text(10, statusX + 22, FOOTER_Y + 6, statusW - 28, "text", status)

    local rightEdge = closeArea().x - 14
    local footer = PAGES[state.page] == "chat" and "dash.footer.chat"
        or (inRun() and "dash.footer" or "dash.footer.hangar")
    local footerX = statusX + statusW + 16
    local footerW = rightEdge - footerX
    -- A long translation (French, German) loses its wide gaps first, then its last part, never a word cut in two.
    local line = apT(footer)
    for _, gap in ipairs({ "   ", "  " }) do
        if width(9, line) <= footerW then break end
        line = line:gsub("  +", gap)
    end
    while width(9, line) > footerW do
        local shorter = line:match("^(.*%S)%s%s+%S.-$")
        if not shorter then break end
        line = shorter
    end
    text(9, footerX, FOOTER_Y + 5, footerW, "ink", line)

    drawClose()
end


local function setOpen(value)
    if state.open == value then return end
    state.open = value
    -- A line left half-typed does not wait for the next opening, where a page key would add to it.
    state.chatInput, state.shift, state.ctrl = "", false, false
    if not value and state.capturing then
        state.capturing = false
        apNetCaptureText("chat", false)
    end
    if _G.apNotifyHide then apNotifyHide(value) end
    pcall(function()
        local gui = Hyperspace.App.gui
        if value and not inRun() then
            return
        end
        if value then
            state.wasPaused = gui.bPaused == true
            gui.bPaused = true
        elseif state.wasPaused ~= nil then
            gui.bPaused = state.wasPaused
            state.wasPaused = nil
        end
    end)
end

function apToggleHud()
    setOpen(not state.open)
    return state.open
end

function apDashboardPage(page)
    for index, name in ipairs(PAGES) do
        if name == page or index == page then
            state.page = index
            return true
        end
    end
    return false
end

function apDashboardOpen()
    return state.open
end

function apDashboardPageForTesting()
    return PAGES[state.page]
end

function apDashboardResetFilterForTesting()
    state.unlockedOnly = nil
end

function apDashboardToneForTesting(tone)
    return THEME_COLORS[themeName()][tone] or ui.COLOR[tone]
end

function apDashboardAreaForTesting(name)
    if name == "window" then return WINDOW end
    return state.areas[name]
end

local function turnPage(step)
    state.page = (state.page - 1 + step) % #PAGES + 1
end

local SHIPS_PAGE = 2

local CHAT_INPUT_MAX = 200

local function chatAppend(typed)
    typed = tostring(typed or ""):gsub("[%z\1-\31\127]", "")
    while typed ~= "" and #state.chatInput + #typed > CHAT_INPUT_MAX do
        typed = typed:gsub("[%z\1-\127\192-\255][\128-\191]*$", "", 1)
    end
    state.chatInput = state.chatInput .. typed
end

-- The Chat page reads what the module saw typed, with the player's keyboard layout (SDL's key codes only
-- name the keys of a US keyboard). An older module has no capture, and the keys are read as before.
local function syncTextCapture()
    local want = state.open and PAGES[state.page] == "chat"
    if want ~= (state.capturing == true) then
        state.capturing = want and apNetCaptureText("chat", true) or false
        if not want then apNetCaptureText("chat", false) end
    end
    if state.capturing then
        chatAppend(apNetTakeText())
    end
end

local function drawOrClose()
    syncTextCapture()
    ui.override = THEME_COLORS[themeName()]
    local ok, err = pcall(drawWindow)
    ui.override = nil
    if not ok then
        setOpen(false)
        dashLog("render interrupted, dashboard closed: " .. tostring(err))
    end
end

-- The title screen has the connection form, which takes TAB for itself: only the hangar opens it, with a seed.
script.on_render_event(Defines.RenderEvents.MAIN_MENU, function() end, function()
    if not state.open then return end
    if not (inHangar() and hasSeed()) then
        setOpen(false)
        return
    end
    drawOrClose()
end)

script.on_render_event(Defines.RenderEvents.GUI_CONTAINER, function() end, function()
    if not state.open then return end
    if not inRun() then
        setOpen(false)
        return
    end
    drawOrClose()
    if _G.apDrawTutorialBanner then pcall(apDrawTutorialBanner) end
end)

local PAGE_KEYS = {
    [Defines.SDL.KEY_1] = 1, [Defines.SDL.KEY_2] = 2, [Defines.SDL.KEY_3] = 3,
    [Defines.SDL.KEY_4] = 4, [Defines.SDL.KEY_5] = 5, [Defines.SDL.KEY_6] = 6,
    -- The same top row on an AZERTY keyboard, without Shift: & é " ' ( -
    [38] = 1, [233] = 2, [34] = 3, [39] = 4, [40] = 5, [45] = 6,
}

-- On the Chat page every key types, except those that close the window or turn the page with nothing typed.
local function chatKey(key)
    -- Text typed before this key (same frame) comes first: Enter right after a letter sends that letter too.
    if state.capturing then
        chatAppend(apNetTakeText())
    end
    if key == Defines.SDL.KEY_LSHIFT or key == Defines.SDL.KEY_RSHIFT then
        state.shift = true
        return true
    end
    if key == Defines.SDL.KEY_LCTRL or key == Defines.SDL.KEY_RCTRL then
        state.ctrl = true
        return true
    end
    if state.ctrl and key == Defines.SDL.KEY_v then
        local pasted = (_G.apNetClipboard and apNetClipboard() or ""):gsub("[\r\n]+", " ")
        chatAppend(pasted)
        return true
    end
    if key == Defines.SDL.KEY_RETURN or key == Defines.SDL.KEY_KP_ENTER then
        if state.chatInput:match("%S") and _G.apChatSend then
            apChatSend(state.chatInput)
            state.chatInput = ""
            state.scroll.chat = 0
        end
        return true
    end
    if key == Defines.SDL.KEY_BACKSPACE then
        state.chatInput = state.chatInput:gsub("[%z\1-\127\192-\255][\128-\191]*$", "", 1)
        return true
    end
    if (key == Defines.SDL.KEY_LEFT or key == Defines.SDL.KEY_RIGHT) and state.chatInput == "" then
        return false
    end
    if state.capturing then
        -- Text typed this frame arrives from the module before the next drawing.
        return true
    end
    local c = _G.apChatKeyCharacter and apChatKeyCharacter(key, state.shift) or nil
    if c ~= nil then
        chatAppend(c)
    end
    -- Anything else on this page is swallowed: the game behind must not read the letters typed.
    return true
end

script.on_internal_event(Defines.InternalEvents.ON_KEY_UP, function(key)
    if key == Defines.SDL.KEY_LSHIFT or key == Defines.SDL.KEY_RSHIFT then
        state.shift = false
    elseif key == Defines.SDL.KEY_LCTRL or key == Defines.SDL.KEY_RCTRL then
        state.ctrl = false
    end
    return Defines.Chain.CONTINUE
end)

script.on_internal_event(Defines.InternalEvents.ON_KEY_DOWN, function(key)
    if key == Defines.SDL.KEY_TAB then
        if state.open then
            setOpen(false)
        elseif inRun() then
            setOpen(true)
        elseif inHangar() and hasSeed() then
            state.page = SHIPS_PAGE
            setOpen(true)
        end
        return Defines.Chain.CONTINUE
    end
    if not state.open then
        return Defines.Chain.CONTINUE
    end
    if key == Defines.SDL.KEY_u and state.page == SHIPS_PAGE then
        toggleUnlockedOnly()
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_ESCAPE then
        setOpen(false)
        return Defines.Chain.PREEMPT
    end
    if PAGES[state.page] == "chat" and chatKey(key) then
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_LEFT then
        turnPage(-1)
        return Defines.Chain.PREEMPT
    end
    if key == Defines.SDL.KEY_RIGHT then
        turnPage(1)
        return Defines.Chain.PREEMPT
    end
    if PAGE_KEYS[key] then
        state.page = PAGE_KEYS[key]
        return Defines.Chain.PREEMPT
    end
    -- The hangar reads keys too, and nothing behind the window should change.
    return inRun() and Defines.Chain.CONTINUE or Defines.Chain.PREEMPT
end)

script.on_internal_event(Defines.InternalEvents.ON_MOUSE_L_BUTTON_DOWN, function(x, y)
    if not state.open then
        return Defines.Chain.CONTINUE
    end
    x, y = apMousePosition(x, y)
    if not inside(WINDOW, x, y) then
        setOpen(false)
        return Defines.Chain.PREEMPT
    end
    for name, area in pairs(state.areas) do
        if inside(area, x, y) then
            local kind, index = name:match("^(%a+):(%d+)$")
            if name == "close" then
                setOpen(false)
            elseif name == "deathlink" then
                apDeathLinkToggle()
            elseif kind == "tab" then
                state.page = tonumber(index)
            elseif kind == "cat" then
                state.category = tonumber(index)
            elseif kind == "go" then
                state.page, state.category = 4, tonumber(index)
            elseif kind == "filter" then
                toggleUnlockedOnly()
            end
        end
    end
    return Defines.Chain.PREEMPT
end)

script.on_internal_event(Defines.InternalEvents.ON_MOUSE_SCROLL, function(direction)
    if not state.open then
        return Defines.Chain.CONTINUE
    end
    local mx, my = mouse()
    for name, area in pairs(state.areas) do
        local id = name:match("^scroll:(.+)$")
        if id and inside(area, mx, my) then
            local step = (tonumber(direction) or 0) > 0 and 3 or -3
            state.scroll[id] = math.max(0, math.min(area.max, (state.scroll[id] or 0) + step))
        end
    end
    return Defines.Chain.PREEMPT
end)

script.on_init(function()
    setOpen(false)
    state.page, state.category, state.scroll = 1, 1, {}
end)

dashLog("dashboard loaded (TAB in a run or in the hangar)")
