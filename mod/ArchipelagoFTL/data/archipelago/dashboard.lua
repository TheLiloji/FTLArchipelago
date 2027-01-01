local TAG = "[AP-dash] "
-- The TAB opens over the game's windows, whose addons (Onboard UI Rework) also read the mouse and the keys: its
-- handlers run before theirs, so a click on the TAB never buys or refunds what lies under it.
local MOUSE_PRIORITY = 1000


-- The TAB is a set of the game's own windows on a dark screen, like the hangar's "Current Ship Achievements" box:
-- on the left the logo, the page buttons in their window (like the pause menu) and a small window of what
-- matters now; on the right, each page made of a few windows, each with its brown label and its dark well.
-- Multiverse's blue pictures give the same windows in its colours.
local NAV = { x = 16, y = 138, w = 228 }
local NAV_BUTTON_H, NAV_STEP = 26, 38
local LOGO_SIZE, LOGO_Y = 92, 8
local SIDE_BOTTOM = 714
local CONTENT = { x = 250, y = 6, w = 1018, h = 708 }
-- What the windows cover, all together: a click outside them closes the TAB.
local WINDOW = { x = 16, y = 0, w = 1252, h = 714 }
-- Windows side by side overlap their glow: their light rims stand 16 pixels apart.
local OVERLAP = 4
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
        hover = { 0.29, 0.24, 0.25, 1.0 }, faint = { 0.25, 0.22, 0.22, 1.0 }, card = { 0.22, 0.18, 0.19, 1.0 },
        panel_edge = { 0.33, 0.50, 0.48, 1.0 }, label = { 0.92, 0.96, 0.90, 1.0 }, header = { 1.0, 1.0, 1.0, 1.0 },
        ink = { 0.11, 0.11, 0.11, 1.0 }, select = { 1.0, 0.86, 0.30, 1.0 },
        dim = { 0.80, 0.77, 0.75, 1.0 }, useful = { 0.66, 0.80, 1.0, 1.0 }, good = { 0.60, 0.92, 0.60, 1.0 },
    },
    multiverse = {
        border = { 0.35, 0.67, 1.0, 1.0 }, accent = { 0.20, 0.43, 0.78, 1.0 }, title = { 0.78, 0.87, 1.0, 1.0 },
        hover = { 0.13, 0.21, 0.34, 1.0 }, faint = { 0.13, 0.21, 0.33, 1.0 }, card = { 0.09, 0.15, 0.25, 1.0 },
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

-- Trapper's honeycomb, tiled by whole cells (31 x 28 pixels) so it covers a well of any size. Under Multiverse
-- it lies over the game's blue, thinner, so the blue shows through.
local HEX = "dash_hex.png"
local HEX_BLOCK_W, HEX_BLOCK_H = 31 * 30, 28 * 21
local function hexAlpha()
    return themeName() == "multiverse" and 0.55 or 1
end

local function hexPart(x, y, w, h, alpha)
    local texture = ui.image(HEX)
    if not texture or w <= 0 or h <= 0 then return false end
    local bw, bh = math.min(HEX_BLOCK_W, texture.width), math.min(HEX_BLOCK_H, texture.height)
    ui.tilePart(texture, 0, 0, bw, bh, x, y, w, h, false, false, alpha)
    return true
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

-- One of the game's windows with a label, as FTL labels WEAPONS or SUBSYSTEMS: its light frame, a tab of the
-- frame's own colour hanging from the top rim, cut at 45 degrees, its word in the game's outlined font in dark
-- ink, and the dark well with the honeycomb, faint, around and under the tab. Returns the box the old cards were
-- drawn in (title at +10, first line at +32, 16 pixels in), so their drawing lands in the well. raw is a title
-- already translated.
local PANE_LABEL_H = 24
-- 10 pixels of glow, then 10 of the light frame around the tab and the well, as the game's windows leave.
local PANE_RIM = 20
local TAB_H = 28
local TAB_PAD = 12
-- Steps of the 45 degree cut, in pixels, like the stairs of the game's own pixel art.
local TAB_STEP = 2
local linkTone = nil

-- The frame's light colour, taken from the window picture itself (Multiverse's is blue), or a tone: yellow
-- under the mouse, as FTL's buttons turn.
local function frameFill(x, y, w, h, tone)
    if w <= 0 or h <= 0 then return end
    local pic = not tone and ui.gamePicture("options") or nil
    if pic then
        ui.blitPart(pic, 100, 30, 1, 1, x, y, w, h)
    else
        ui.rect(x, y, w, h, tone or "game_light")
    end
end

-- The tab of a pane's title over the top of its well (band: where the tab may go). Returns the tab's box.
-- The game's outlined font when the word fits, else its bold plain one, still in capitals; the small outlined
-- one last.
local TAB_FONTS = { ui.FONT_BUTTON, 12, ui.FONT_BUTTON_SMALL }
local TAB_TEXT_H = { [ui.FONT_BUTTON] = 18, [12] = 12, [ui.FONT_BUTTON_SMALL] = 10 }
-- below: the tab stands on the bottom rim instead (WEAPONS, SUBSYSTEMS), its cut going up.
local function tabFontIndex(room, title)
    for index, candidate in ipairs(TAB_FONTS) do
        if ui.width(candidate, ui.upper(title)) <= room then return index end
    end
    return #TAB_FONTS
end

-- font: forced, the same for windows side by side, or { font = , cut = , pad = } to force the cut and the room on
-- each side of the word as well.
local TAB_CORNER = 6
local function titleTab(band, title, centred, lead, tone, below, font)
    local word = ui.upper(title)
    local forcedCut, pad = nil, TAB_PAD
    if type(font) == "table" then
        -- A long name takes the room beside it before it is cut short.
        pad = math.max(4, math.min(font.pad, math.floor((band.w - lead - ui.width(font.font, word)) / 2)))
        font, forcedCut = font.font, font.cut
    end
    local h = math.min(TAB_H, band.h)
    local sides = centred and 2 or 1
    -- The biggest font the word fits in, its cut given up if need be.
    font = font or TAB_FONTS[tabFontIndex(band.w - 2 * pad - lead, title)]
    -- A narrow window (a tile of the overview) gives its cut up before its word.
    local spare = band.w - 2 * pad - lead - ui.width(font, word)
    local cut = math.max(0, math.min(h, forcedCut or h, math.floor(spare / sides)))
    cut = cut - cut % TAB_STEP
    local tw = math.min(ui.width(font, word), band.w - 2 * pad - lead - sides * cut)
    local tabW = tw + 2 * pad + lead
    local left = centred and band.x + math.floor((band.w - tabW) / 2) or band.x
    local fill = tone == "game_yellow" and "game_yellow" or nil
    local top = below and band.y + band.h - h or band.y
    frameFill(left, top, tabW, h, fill)
    for step = 0, cut - 1, TAB_STEP do
        local columnH = cut - step - TAB_STEP
        local columnY = below and top + h - columnH or top
        frameFill(left + tabW + step, columnY, TAB_STEP, columnH, fill)
        if centred then frameFill(left - step - TAB_STEP, columnY, TAB_STEP, columnH, fill) end
    end
    if fill and not below and not centred and left == band.x then
        -- A yellow tab shows the well's cut corner it covers: cut its own the same way, in the frame's light.
        for row = 0, TAB_CORNER - 1 do
            frameFill(left, top + row, TAB_CORNER - row, 1)
        end
    end
    local ty = top + math.floor((h - TAB_TEXT_H[font]) / 2) - (ui.FONT_BUTTON_DROP[font] or 0)
    ui.text(font, left + pad + lead, ty, tw, "ink", word)
    return { x = left, y = top, w = tabW, h = h, cut = cut }
end

-- The title tab the last pane drew, its slant included: what sits beside it starts past it.
local lastTitleTab = nil

local function pane(x, y, w, h, key, params, centred, raw, titleFont, titleTone)
    titleTone, linkTone = titleTone or linkTone, nil
    ui.gameWindow(x, y, w, h)
    local band = { x = x + PANE_RIM, y = y + PANE_RIM, w = w - 2 * PANE_RIM, h = PANE_LABEL_H }
    -- No title (a tile of the overview): the window and its well alone.
    local title = raw or (key and apT(key, params)) or ""
    local lead = (raw and not centred) and 14 or 0
    if h <= PANE_RIM * 2 + PANE_LABEL_H then
        band.h = h - 2 * PANE_RIM
        ui.gameWell(band.x, band.y, band.w, band.h)
        lastTitleTab = title ~= "" and titleTab(band, title, centred, lead, titleTone, false, titleFont) or nil
        return band.x, band.y, band.w, band.h
    end
    local well = { x = x + PANE_RIM, y = y + PANE_RIM, w = w - 2 * PANE_RIM, h = h - 2 * PANE_RIM }
    ui.gameWell(well.x, well.y, well.w, well.h)
    local top = PANE_RIM + PANE_LABEL_H + 6
    -- The honeycomb fills the whole well, under the title tab too: started under the title, it left a plain band
    -- across the top of every window with a hard edge where the pattern began.
    hexPart(well.x + 6, well.y + 6, well.w - 12, well.h - 12, 0.4)
    band.h = TAB_H
    lastTitleTab = title ~= "" and titleTab(band, title, centred, lead, titleTone, false, titleFont) or nil
    return well.x - 4, y + top - 22, well.w + 8, h - top - PANE_RIM + 22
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

-- The check a hint was clicked for: a yellow frame around its box, its icon or its card, whatever the category.
local function markFrame(box, area)
    if state.mark == nil then return end
    for _, check in ipairs(box.checks or {}) do
        if check.key == state.mark then
            ui.outline(area.x - 2, area.y - 2, area.w + 4, area.h + 4, "game_yellow", 2)
            return
        end
    end
end

-- A window the player can click for more: its name turns yellow under the mouse, as FTL's buttons do. Call it
-- just before drawing the window.
local function link(name, x, y, w, h)
    local area = { x = x, y = y, w = w, h = h }
    state.areas[name] = area
    if hovered(area) then linkTone = "game_yellow" end
    return area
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

-- The ship an achievement belongs to (Kestrel, Engi...), nil for a general one.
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

local function shipRows()
    local unlocked = unlockedLayouts()
    local book = ((_G.apContractState or {}).locNames) or {}
    local rows, open, total = {}, 0, 0
    for _, ship in ipairs(apSeedShips()) do
        local row = { base = ship.name, layouts = {}, remaining = 0, playable = false }
        local inSeed = 0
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
                inSeed = inSeed + 1
                if unlocked[name] and not waiting then
                    open = open + 1
                    row.playable = true
                    if _G.apVictoryStillCounts and apVictoryStillCounts(name) then
                        row.victoryCounts = true
                    end
                end
            else
                -- Left out of the seed: still shown, greyed and said, so it does not just vanish from the ship.
                row.layouts[#row.layouts + 1] = { name = name, letter = string.char(65 + index), outOfSeed = true }
            end
        end
        for key in pairs(book) do
            -- A class name can hold an underscore itself (Multiverse's PLAYER_SHIP_AUTO_FED).
            -- Ship Victories seeds share their checks per cruiser: "cruiser:PLAYER_SHIP_HARD:sector:2".
            local prefix = tostring(key):match("^(PLAYER_SHIP_[%w_]+)")
                or tostring(key):match("^cruiser:(PLAYER_SHIP_[%w_]-):")
            -- Its packages at the AP STORE belong to the ship too: the Checks page counts them for it.
            if prefix == nil and tostring(key):sub(1, 5) == "shop:" and _G.apShopSlotWhere then
                prefix = apShopSlotWhere(key)
            end
            -- So do its ship achievements: the Achievements page counts them under "this ship".
            if prefix == nil and tostring(key):sub(1, 4) == "ach:" then
                prefix = shipOfAchievement(tostring(key):sub(5))
            end
            if prefix and prefix:gsub("_[23]$", "") == ship.name and not sentCheck(key) then
                row.remaining = row.remaining + 1
            end
        end
        if inSeed > 0 then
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
            local name = Hyperspace.ShipSystem.SystemIdToName(list[i].iSystemType)
            aboard[name] = (_G.apSystemRunInfo and apSystemRunInfo(name)) or true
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
            aboard = aboard[system.id] ~= nil,
            run = type(aboard[system.id]) == "table" and aboard[system.id] or nil,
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

-- The state in one word for the label of the window under the buttons, its tone, and the line under it.
local function statusLine()
    if _G.apSoloEnabled then
        return apT("dash.side.solo"), "good", apT("dash.status.solo")
    end
    if _G.apNetConnected and apNetConnected() and hasSeed() then
        local slot = _G.apOwnSlotName and apOwnSlotName() or "?"
        return apT("dash.side.online"), "good", tostring(slot), 12
    end
    if hasSeed() then
        return apT("dash.side.offline"), "warn", apT("dash.status.offline")
    end
    return apT("dash.side.noseed"), "dim", apT("dash.status.noseed")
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
    ui.wrapped(10, x + 16, y + 44, w - 32, "dim", apT("hud.no_seed.how") .. "\n" .. apT("hud.no_seed.solo"))
end

-- A count with its gauge, the label on the left and the count on the right: pips when there are a few, a bar
-- otherwise.
local function gauge(x, y, w, name, done, total, labelW)
    local complete = total > 0 and done >= total
    local count = apT("dash.fraction", { done = done, total = total })
    local countW = math.max(width(9, count), width(9, "88 / 88"))
    text(9, x, y, labelW - 8, "dim", name)
    textRight(9, x + w, y, countW, complete and "good" or "text", count)
    local gx, gw = x + labelW, w - labelW - countW - 12
    if total > 0 and total <= 12 then
        local pip = math.floor((gw - (total - 1) * 3) / total)
        for i = 1, total do
            rect(gx + (i - 1) * (pip + 3), y + 4, pip, 6, i <= done and (complete and "good" or "game_light") or "faint")
        end
    else
        bar(gx, y + 4, gw, 6, total > 0 and done / total or 0, complete and "good" or "border")
    end
end

local function drawGoalCard(x, y, w, h)
    x, y, w, h = pane(x, y, w, h, "dash.goal.title")
    local goal = apGoalText()
    if goal == nil then
        text(12, x + 16, y + 34, w - 32, "dim", apT("dash.goal.unknown"))
        return
    end
    local font = ui.fittingFont({ 18, 12 }, w - 32, goal.headline)
    text(font, x + 16, y + 30, w - 32, goal.reached and "good" or "title", goal.headline)
    local lineY = y + 60
    -- Warnings first: the card has room for two or three lines above its gauges, the goal's details come after.
    local lines = {}
    if _G.apAdvancedEditionOff and apAdvancedEditionOff() then
        lines[#lines + 1] = { text = apT("hud.advanced_off"), tone = "warn" }
    end
    local versions = _G.apVersionMismatch and apVersionMismatch() or nil
    if versions ~= nil then
        lines[#lines + 1] = { text = apT("dash.goal.version", versions), tone = "warn" }
    end
    for _, line in ipairs(goal.lines) do lines[#lines + 1] = line end
    local gauges = goal.archives and 2 or 1
    local gaugeTop = y + h - 8 - gauges * 18
    for _, line in ipairs(lines) do
        if lineY + 12 > gaugeTop then break end
        text(9, x + 16, lineY, w - 32, line.tone, line.text)
        lineY = lineY + 14
    end
    local labelW = math.min(130, math.floor((w - 32) * 0.3))
    gauge(x + 16, gaugeTop, w - 32, apT("home.goal.victories"), goal.done, goal.total, labelW)
    if goal.archives then
        gauge(x + 16, gaugeTop + 18, w - 32, apT("home.goal.archives"), goal.archives.done, goal.archives.total,
            labelW)
    end
end

local function drawChecksCard(x, y, w, h, book)
    x, y, w, h = pane(x, y, w, h, "dash.checks.title")
    if book.total == 0 then
        text(12, x + 16, y + 34, w - 32, "dim", apT("hud.not_connected"))
        return
    end
    local done = book.done >= book.total
    text(24, x + 16, y + 30, w - 140, done and "good" or "text",
        apT("dash.checks.count", { done = book.done, total = book.total }))
    textRight(12, x + w - 16, y + 38, 120, "dim",
        apT("dash.percent", { n = math.floor(100 * book.done / book.total) }))
    bar(x + 16, y + 70, w - 32, 6, book.done / book.total, done and "good" or "border")
    local notes = {}
    local waiting = _G.apPendingCheckCount and apPendingCheckCount() or 0
    if waiting > 0 then notes[#notes + 1] = apT("hud.checks_waiting", { n = waiting }) end
    local online = _G.apNetState and _G.apNetState.connected
    if not online and not _G.apSoloEnabled then notes[#notes + 1] = apT("hud.link_lost") end
    if #notes > 0 then
        text(9, x + 16, y + 84, w - 32, "warn", table.concat(notes, "   "))
    end
end

-- A tile of the overview, as the game's counters (scrap, fuel): the number big, its name under it.
local function drawTile(x, y, w, h, key, value, sub, tone)
    local labelTone = linkTone or "game_light"
    x, y, w, h = pane(x, y, w, h, nil, nil, true)
    local font = ui.fittingFont({ 24, 18, 13 }, w - 24, value)
    local labelLines = math.min(2, ui.lineCount(10, w - 24, apT(key)))
    -- The big digits print about half their size below the y given.
    local drop = math.floor(font / 2)
    local block = font + 6 + labelLines * 14 + (sub and 14 or 0)
    -- The well runs from 8 pixels above the box pane gives back to its bottom.
    local top = y - 8 + math.floor((h + 8 - block) / 2)
    textCenter(font, x + math.floor(w / 2), top - drop, w - 24, tone or "text", value)
    local ly = top + font + 6
    for _, line in ipairs(ui.lines(10, apT(key), w - 24, 2)) do
        textCenter(10, x + math.floor(w / 2), ly, w - 24, labelTone, line)
        ly = ly + 14
    end
    if sub then
        textCenter(9, x + math.floor(w / 2), ly, w - 24, "dim", sub)
    end
end

local function drawCategoriesCard(x, y, w, h, book)
    x, y, w, h = pane(x, y, w, h, "dash.bycat.title")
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
    local rowH = math.min(44, math.floor((h - 34) / math.max(1, perColumn)))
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
    x, y, w, h = pane(x, y, w, h, "dash.links.title")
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
-- The flown ship's achievements still to do, each with what it asks: no need to look them up while playing.
local function runAchievementLines()
    local lines = {}
    if not hasSeed() then
        return lines
    end
    local ok, flown = pcall(function() return Hyperspace.ships.player.myBlueprint.blueprintName end)
    if not ok or flown == nil then
        return lines
    end
    local base = (tostring(flown):gsub("_[23]$", ""))
    local names = ((_G.apContractState or {}).locNames) or {}
    for _, id in ipairs((((_G.apGameData or {}).shipAchievements) or {})[base] or {}) do
        local key = "ach:" .. id
        local desc = _G.apAchievementDesc and apAchievementDesc(id)
        if names[key] ~= nil and not sentCheck(key) and desc then
            lines[#lines + 1] = { key = "dash.run.achievement", tone = "dim",
                                  params = { name = apAchievementLabel(id), desc = desc } }
        end
    end
    return lines
end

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
    for _, line in ipairs(runAchievementLines()) do lines[#lines + 1] = line end
    return lines
end

-- A line too wide for the card wraps onto a second one (translations run longer than English).
local function runLineHeight(line, w)
    -- Counted the way FTL wraps them: an estimate from the width let a three-line entry touch the next one.
    local lines = ui.lineCount(10, math.max(40, w - 32), apT(line.key, line.params))
    return 20 + (lines - 1) * math.max(14, ui.lineHeight(10, 14))
end

local function runCardHeight(lines, w)
    local h = 40
    for _, line in ipairs(lines) do
        h = h + runLineHeight(line, w)
    end
    return h
end

local function drawRunCard(x, y, w, h, lines)
    x, y, w, h = pane(x, y, w, h, "dash.run.title")
    local lineY = y + 32
    for _, line in ipairs(lines) do
        ui.wrapped(10, x + 16, lineY, w - 32, line.tone, apT(line.key, line.params))
        lineY = lineY + runLineHeight(line, w)
    end
end

-- Archipelago's item classes: progression green, useful blue, trap red, filler grey.
local CLASS_TONE = { p = "good", u = "useful", t = "bad", f = "dim" }
local function classTone(entry)
    return CLASS_TONE[entry.class] or "text"
end

-- What the colours mean, right of the journal's title when it fits; false when it does not.
local function drawClassLegend(right, y, room)
    local words, total = {}, 0
    for _, pair in ipairs({ { "p", "dash.class.p" }, { "u", "dash.class.u" }, { "t", "dash.class.t" },
                            { "f", "dash.class.f" } }) do
        local word = apT(pair[2])
        words[#words + 1] = { code = pair[1], word = word, w = width(9, word) }
        total = total + words[#words].w + (#words > 1 and 10 or 0)
    end
    if total + 12 > room then
        return false
    end
    -- On a dark strip, so the grey of filler reads on the brown label as it does in the list.
    rect(right - total - 6, y + 1, total + 12, 14, "window", 0.8)
    for index = #words, 1, -1 do
        local entry = words[index]
        textRight(9, right, y, entry.w, CLASS_TONE[entry.code], entry.word)
        right = right - entry.w - 10
    end
    return true
end

local function drawRecentCard(x, y, w, h)
    x, y, w, h = pane(x, y, w, h, "dash.recent.title")
    local history = _G.apReceivedHistory or {}
    if #history == 0 then
        ui.wrapped(10, x + 16, y + 34, w - 32, "dim", apT("dash.recent.none"))
        return
    end
    -- The same item from the same player in a row is one line, with how many came ("Weapon Bundle 3 x13").
    local grouped = {}
    for _, entry in ipairs(history) do
        local last = grouped[#grouped]
        if last and last.entry.item == entry.item and last.entry.sender == entry.sender then
            last.count = last.count + 1
        else
            grouped[#grouped + 1] = { entry = entry, count = 1 }
        end
    end
    local lineY = y + 32
    for _, group in ipairs(grouped) do
        if lineY + 16 > y + h - 8 then break end
        local entry = group.entry
        local senderW = 0
        if entry.sender and entry.sender ~= "" then
            local sender = apT("dash.recent.from", { sender = entry.sender })
            senderW = math.min(width(9, sender), math.floor((w - 32) * 0.4))
            textRight(9, x + w - 16, lineY + 2, senderW, "dim", sender)
        end
        text(10, x + 16, lineY, w - 40 - senderW, classTone(entry),
            group.count > 1 and (entry.item .. " x" .. group.count) or entry.item)
        lineY = lineY + 20
    end
end

local function drawHintCard(x, y, w, h)
    x, y, w, h = pane(x, y, w, h, "hud.hints")
    -- As many as the window holds, two lines each: a hint's names are long.
    local room = math.max(1, math.floor((h - 40) / 34))
    local hints = _G.apHintsForDisplay and apHintsForDisplay(room) or {}
    if #hints == 0 then
        ui.wrapped(10, x + 16, y + 32, w - 32, "dim", apT("dash.hints.none"))
        return
    end
    for index = 1, math.min(room, #hints) do
        ui.wrapped(10, x + 16, y + 32 + (index - 1) * 34, w - 32, "text", apHintLine(hints[index]))
    end
end

-- The overview's windows: the goal and the counts on the left, what happens (checks, links, this run, the
-- latest items) on the right.
local function drawOverview(x, y, w, h)
    local book = checkBook()
    local leftW = 624
    local rx, rw = x + leftW - OVERLAP, w - leftW + OVERLAP
    local goalH, tileH, hintH = 184, 124, 140
    if hasSeed() then
        drawGoalCard(x, y, leftW, goalH)
    else
        local px, py, pw = pane(x, y, leftW, goalH, "dash.goal.title")
        drawNoSeed(px, py + 12, pw)
    end
    local tileY = y + goalH - OVERLAP
    local tileW = math.floor((leftW + OVERLAP * 3) / 4)
    local _, openLayouts, totalLayouts = shipRows()
    local _, unlockedSystems, reactor = systemRows()
    local systemsTotal = #(((_G.apGameData or {}).systems) or {})
    local function tileX(index) return x + (index - 1) * (tileW - OVERLAP) end
    local archives = _G.apGoalArchives and apGoalArchives() or nil
    link("page:2", tileX(1), tileY, tileW, tileH)
    drawTile(tileX(1), tileY, tileW, tileH, "dash.tile.ships",
        apT("dash.fraction", { done = openLayouts, total = totalLayouts }))
    link("page:3:systems", tileX(2), tileY, tileW, tileH)
    drawTile(tileX(2), tileY, tileW, tileH, "dash.tile.systems",
        apT("dash.fraction", { done = unlockedSystems, total = systemsTotal }))
    link("page:3:starts", tileX(3), tileY, tileW, tileH)
    drawTile(tileX(3), tileY, tileW, tileH, "dash.tile.starts",
        apT("dash.plus", { n = startLevels() + reactor }),
        reactor > 0 and apT("dash.tile.reactor", { n = reactor }) or nil,
        startLevels() + reactor > 0 and "good" or nil)
    local lastW = x + leftW - tileX(4)
    link("page:5:archives", tileX(4), tileY, lastW, tileH)
    if archives ~= nil then
        drawTile(tileX(4), tileY, lastW, tileH, "dash.tile.archives",
            apT("dash.fraction", { done = math.min(archives, _G.apReceivedArchives and apReceivedArchives() or 0),
                                   total = archives }))
    else
        local hintCount = #(_G.apHintsForDisplay and apHintsForDisplay(999) or {})
        drawTile(tileX(4), tileY, lastW, tileH, "dash.tile.hints", tostring(hintCount))
    end
    local catY = tileY + tileH - OVERLAP
    -- The categories take the room their rows need; the hints have the rest.
    local shownCount = 0
    for _, name in ipairs(CATEGORIES) do
        if book.byCategory[name].total > 0 then shownCount = shownCount + 1 end
    end
    local catH = 2 * PANE_RIM + PANE_LABEL_H + 6 + 16 + math.max(1, math.ceil(shownCount / 2)) * 44
    local hintY = math.min(y + h - hintH, catY + catH - OVERLAP)
    drawCategoriesCard(x, catY, leftW, hintY + OVERLAP - catY, book)
    link("page:5:hints", x, hintY, leftW, y + h - hintY)
    drawHintCard(x, hintY, leftW, y + h - hintY)

    local checksH, linksH = 160, 104
    link("page:4", rx, y, rw, checksH)
    drawChecksCard(rx, y, rw, checksH, book)
    local nextY = y + checksH - OVERLAP
    drawLinksCard(rx, nextY, rw, linksH)
    nextY = nextY + linksH - OVERLAP
    local lines = runLines()
    if #lines > 0 then
        -- Measured at the width the lines are drawn at, inside the pane's rim.
        local runH = runCardHeight(lines, rw - 2 * PANE_RIM + 8) + 46
        drawRunCard(rx, nextY, rw, runH, lines)
        nextY = nextY + runH - OVERLAP
    end
    link("page:5:recent", rx, nextY, rw, y + h - nextY)
    drawRecentCard(rx, nextY, rw, y + h - nextY)
end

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

-- sector_locks: the passes each layout holds, out of the two it can get, under its picture ("Type A: 1/2").
local function sectorPasses()
    local locks = _G.apSeedOption and apSeedOption("sector_locks")
    if locks ~= 1 and locks ~= true then
        return nil
    end
    return ((_G.apInventory or {}).passes) or {}
end

-- A ship in its own window, its name on the label: its layouts side by side, in colour once unlocked, then what
-- is left to do with it.
local function drawShipPane(row, x, y, w, h, titleFont)
    local any = row.playable
    local spent = row.remaining == 0
    local px, py, pw, ph = pane(x, y, w, h, nil, nil, true, row.label, titleFont)
    local wx, wy, ww = px + 4, py + 22, pw - 8
    local passes = sectorPasses()
    local count = #row.layouts
    local miniGap = 8
    -- Sized as for three layouts, so a ship with two shows them as big as the others, not bigger.
    local slots = math.max(3, count)
    local miniW = math.min(96, math.floor((ww - 16 - miniGap * (slots - 1)) / slots))
    local miniH = math.floor(miniW * 121 / 191)
    local mx = wx + math.floor((ww - (count * miniW + (count - 1) * miniGap)) / 2)
    local wellH = ph - 22
    -- Room for the lines under the count in every window, used or not (Multiverse adds the species): the
    -- pictures of a row stay level.
    local contentH = miniH + 18 + 18 + 14 + (_G.apGameName == "FTL Multiverse" and 14 or 0)
    local my = wy + math.max(6, math.floor((wellH - contentH) / 2))
    for _, layout in ipairs(row.layouts) do
        if not ui.shipMini(layout.name, mx, my, miniW, miniH, layout.unlocked and (spent and 0.5 or 1) or (layout.outOfSeed and 0.12 or 0.3)) then
            rect(mx, my, miniW, miniH, layout.unlocked and "faint" or "card")
        end
        -- With sector locks the short form on every ship alike ("A: 1/2"): two long ones side by side touched.
        local typeLabel = passes == nil and apT("dash.ships.type", { letter = layout.letter })
            or apT("dash.ships.type.passes_short", { letter = layout.letter, n = math.min(2, passes[layout.name] or 0) })
        if layout.waiting then
            typeLabel = apT("dash.ships.needs_a", { letter = layout.letter })
        elseif layout.outOfSeed then
            -- Said over its faded picture, as the hangar's ship list does: under it there is only room for the letter.
            typeLabel = layout.letter
            ui.textCenterTwoLines(8, mx + math.floor(miniW / 2), my + math.floor(miniH / 2) - 5, miniW - 4, 11, "text",
                apT("hangar.out_of_seed"))
        end
        textCenter(9, mx + math.floor(miniW / 2), my + miniH + 4, miniW + miniGap,
            layout.waiting and "warn" or (layout.unlocked and "text" or "dim"), typeLabel)
        mx = mx + miniW + miniGap
    end
    local lineY = my + miniH + 20
    local remaining = row.remaining > 0 and apT("dash.ships.remaining", { n = row.remaining })
        or apT("dash.ships.clear")
    textCenter(10, wx + math.floor(ww / 2), lineY, ww - 16, any and (spent and "good" or "text") or "dim", remaining)
    -- Under Multiverse, the race of the ship's crew.
    if row.species then
        lineY = lineY + 14
        textCenter(9, wx + math.floor(ww / 2), lineY + 2, ww - 16, "dim", row.species)
    end
    -- The race takes the line of the "Sector Passes" caption: the counts under each picture say enough.
    if passes ~= nil then
        if not row.species then
            textCenter(9, wx + math.floor(ww / 2), lineY + 16, ww - 16, "dim", apT("dash.ships.passes"))
        end
    elseif row.victoryCounts then
        -- A ship to pick for the goal: one of its layouts has not won yet.
        textCenter(9, wx + math.floor(ww / 2), lineY + 16, ww - 16, "good", apT("dash.ships.victory_counts"))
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

local function drawFilter(x, y, w)
    local caption = apT("dash.ships.filter")
    local boxW = math.min(w, width(9, caption) + 30)
    local area = { x = x + w - boxW, y = y - 3, w = boxW, h = 20 }
    state.areas["filter:1"] = area
    ui.gameCheckbox(area.x + 4, area.y + 3, unlockedOnly(), caption, boxW - 4, hovered(area))
    return boxW
end

local SHIP_COLUMNS, SHIP_PANE_H = 4, 196
-- Every ship's name in the same font and the same tab, whatever the language and the ships shown: the outlined
-- font of the other tabs is too wide for half of them ("CROISEUR FÉDÉRATION", "FEDERATION CRUISER").
local SHIP_TAB = { font = 12, cut = 8, pad = 7 }

-- A window on top with the count and the filter, then a window for each ship, four in a row; a seed with more
-- ships than fit (Multiverse) scrolls.
local function drawShips(x, y, w, h)
    local rows, open, total = shipRows()
    rows = rankedRows(rows)
    -- The count on the label, the filter at its right end: a window with no well.
    local topH = 64
    local bx, by, bw = pane(x, y, w, topH, "dash.ships.header", { done = open, total = total })
    drawFilter(bx + 10, by + 7, bw - 20)
    local top = y + topH - OVERLAP
    local lines = {}
    for index, row in ipairs(rows) do
        local line = math.floor((index - 1) / SHIP_COLUMNS) + 1
        lines[line] = lines[line] or {}
        lines[line][#lines[line] + 1] = row
    end
    local step = SHIP_PANE_H - OVERLAP
    scrollList("ships", { x = x, y = top, w = w, h = y + h - top, gap = -OVERLAP }, lines, step,
        function(line, rx, ry, rw)
            local cw = math.floor((rw + OVERLAP * (SHIP_COLUMNS - 1)) / SHIP_COLUMNS)
            for column, row in ipairs(line) do
                local px = rx + (column - 1) * (cw - OVERLAP)
                state.shipTargets[#state.shipTargets + 1] = row.base
                link("ship:" .. #state.shipTargets, px, ry, cw, SHIP_PANE_H)
                drawShipPane(row, px, ry, cw, SHIP_PANE_H, SHIP_TAB)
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

-- What came of a system, in words: never a "?" when the seed gives no count of its upgrades.
local function systemStatus(row)
    local known = row.total ~= nil and row.total > 0
    local counted = row.aboard or row.received > 0
    if row.locked and counted and known then
        return apT("dash.system.aboard", { received = row.received, total = row.total })
    elseif row.locked and row.received > 0 then
        -- No known count of upgrades (no progressive upgrades in this seed, or the demo).
        return apT(row.received == 1 and "hud.system.received.one" or "hud.system.received", { n = row.received })
    elseif row.locked and counted then
        return apT("dash.system.on_board")
    elseif row.locked then
        return apT("dash.system.locked")
    elseif known and row.received >= row.total then
        return apT("hud.system.max")
    elseif known then
        return apT("hud.system.progress", { received = row.received, total = row.total })
    end
    return apT("hud.system.received", { n = row.received })
end

-- FTL's own split of the ship's systems, the order of its bottom bar.
local SYSTEM_GROUPS = {
    { "shields", "engines", "medbay", "clonebay", "oxygen", "teleporter", "cloaking", "artillery", "mind",
      "hacking", "weapons", "drones" },
    { "pilot", "sensors", "doors", "battery" },
}
local SYSTEM_COLUMN_W = 80
local BAR_W, BAR_H, BAR_GAP = 32, 10, 4

-- Upgrades a system has used in this run: its levels above the hull's own and the free ones, at most what came.
local function installedUpgrades(row)
    local run = row.run
    if run == nil then return 0 end
    return math.max(0, math.min(row.received, run.level - run.base - run.start))
end

-- A system's levels as FTL's upgrade screen draws them: bars stacked from the bottom. First the free ones in
-- blue: the levels the ship starts with (level 1 out of a run, the ship's own level in a run) and the Head Starts.
-- Then the upgrades received, green; then empty frames for the ones the seed still holds. In a run the ones on
-- the ship are filled and the ones still to buy are green frames, as in the store. A system the player does not
-- have yet shows its base level as a frame: it is not free until its blueprint comes.
local function powerBars(row, centre, bottom, maxH)
    local total = (row.total and row.total > 0) and row.total or row.received
    local base = row.run and math.max(1, row.run.base or 1) or 1
    local owned = row.aboard or not row.locked
    local free = row.start or 0
    local count = base + free + total
    if row.run and row.run.gameMax then count = math.min(count, row.run.gameMax) end
    if count <= 0 then return end
    local step = math.max(4, math.min(BAR_H + BAR_GAP, math.floor(maxH / count)))
    local barH = math.max(2, step - BAR_GAP)
    local inRunNow = inRun()
    local installed = installedUpgrades(row)
    local bx = math.floor(centre - BAR_W / 2)
    for level = 1, count do
        local by = bottom - level * step + BAR_GAP
        local upgrade = level - base - free
        if level <= base + free and owned then
            rect(bx, by, BAR_W, barH, "useful")
        elseif upgrade >= 1 and upgrade <= row.received then
            if not inRunNow or upgrade <= installed then
                rect(bx, by, BAR_W, barH, "good")
            else
                outline(bx, by, BAR_W, barH, "good", 2)
            end
        else
            -- Not received yet: the same faint frame on every column, the padlock tells a locked system.
            outline(bx, by, BAR_W, barH, "panel_edge", 1)
        end
    end
end

-- The game's padlock, on a system that has no blueprint yet.
local function padlock(x, y)
    local lock = ui.image("customizeUI/box_lock_on.png")
    if lock then
        Graphics.CSurface.GL_BlitPixelImage(lock, x, y, 16, 22, 0, Graphics.GL_Color(1, 1, 1, 1), false)
    end
end

-- A window of system columns, as the game's bottom bar: bars over each icon, the label on a tab under them.
-- Each column can be pointed at and clicked: the window beside says what it is.
local function systemBay(x, y, w, h, rows, key)
    ui.gameWindow(x, y, w, h)
    local well = { x = x + PANE_RIM, y = y + PANE_RIM, w = w - 2 * PANE_RIM, h = h - 2 * PANE_RIM }
    ui.gameWell(well.x, well.y, well.w, well.h)
    hexPart(well.x + 6, well.y + 6, well.w - 12, well.h - TAB_H - 12, 0.4)
    local columnW = math.floor(well.w / math.max(1, #rows))
    local iconTop = well.y + well.h - TAB_H - 8 - ICON_SIZE
    for index, row in ipairs(rows) do
        local cx = well.x + (index - 1) * columnW
        local centre = cx + math.floor(columnW / 2)
        state.systemTargets[#state.systemTargets + 1] = row.id
        local area = link("system:" .. #state.systemTargets, cx + 2, well.y + 4, columnW - 4, iconTop + ICON_SIZE - well.y - 4)
        linkTone = nil
        local chosen = state.system == row.id
        if chosen or hovered(area) then
            rect(area.x, area.y, area.w, area.h, chosen and "hover" or "faint", chosen and 1 or 0.6)
            if chosen then outline(area.x, area.y, area.w, area.h, "game_yellow", 2) end
        end
        local icon = systemIcon(row.id, not row.locked or row.aboard)
        if icon then
            Graphics.CSurface.GL_BlitPixelImage(icon, centre - ICON_SIZE / 2, iconTop, ICON_SIZE, ICON_SIZE, 0,
                Graphics.GL_Color(1, 1, 1, 1), false)
        else
            textCenter(10, centre, iconTop + ICON_SIZE / 2 - 6, columnW - 8, row.locked and "dim" or "text", row.name)
        end
        powerBars(row, centre, iconTop + 6, iconTop - well.y - 14)
        if row.locked and not row.aboard then padlock(centre + 10, iconTop + 34) end
    end
    titleTab({ x = well.x, y = well.y, w = well.w, h = well.h }, apT(key), false, 0, nil, true)
end

-- The window of the system pointed at or chosen: its name, what came of it and its checks, ticked when sent.
-- A system's levels split as its bars are: the free ones (the ship's own, then the Head Starts), the upgrades
-- received, the ones still to come. Each group is { from, to, kind }.
local function levelGroups(row)
    local total = (row.total and row.total > 0) and row.total or row.received
    local base = row.run and math.max(1, row.run.base or 1) or 1
    local owned = row.aboard or not row.locked
    local free = row.start or 0
    local count = base + free + total
    if row.run and row.run.gameMax then count = math.min(count, row.run.gameMax) end
    local groups, level = {}, 0
    local function add(n, kind)
        n = math.min(n, count - level)
        if n <= 0 then return end
        groups[#groups + 1] = { from = level + 1, to = level + n, kind = kind }
        level = level + n
    end
    add(base, owned and "base" or "blueprint")
    add(free, owned and "start" or "missing")
    if inRun() and row.run then
        -- In a run, as the bars: the upgrades already bought on the ship, then the ones still to buy.
        local installed = installedUpgrades(row)
        add(installed, "installed")
        add(row.received - installed, "to_buy")
    else
        add(row.received, "received")
    end
    add(count - level, "missing")
    return groups
end

-- The items of the seed this system still waits for, by name: its blueprint while it is locked, then its
-- Progressive copies not received yet (one item may carry several levels with full_system_upgrades). A ship's own
-- copies ("Kestrel Cruiser: Progressive Shields") are left out: their count is per ship.
local function itemsToReceive(row)
    local list = {}
    for name, descriptor in pairs(((_G.apContractState or {}).itemDescriptors) or {}) do
        if type(descriptor) == "table" and descriptor.sys == row.id and descriptor.ship == nil
            and (descriptor.k == "cap" or descriptor.k == "cap_unlock") then
            if descriptor.n == 0 then
                if row.locked then list[#list + 1] = { name = tostring(name), count = 1 } end
            else
                local per = math.max(1, tonumber(descriptor.n) or 1)
                local left = math.ceil(math.max(0, (row.total or 0) - row.received) / per)
                if left > 0 then list[#list + 1] = { name = tostring(name), count = left } end
            end
        end
    end
    table.sort(list, function(p, q) return p.name < q.name end)
    return list
end

local LEVEL_KINDS = {
    base = { tone = "useful", fill = true, key = "dash.system.base" },
    start = { tone = "useful", fill = true },
    received = { tone = "good", fill = true, key = "dash.system.lv.received" },
    installed = { tone = "good", fill = true, key = "dash.system.lv.installed" },
    to_buy = { tone = "good", frame = "good", key = "dash.system.lv.to_buy" },
    missing = { tone = "dim", key = "dash.system.lv.missing" },
    blueprint = { tone = "dim", key = "dash.system.lv.blueprint" },
}

local function systemDetail(x, y, w, h, row)
    local px, py, pw, ph = pane(x, y, w, h, nil, nil, false, row.name, nil, row.locked and "dim" or nil)
    local lx, ly = px + 16, py + 32
    local icon = systemIcon(row.id, not row.locked or row.aboard)
    local tx = lx
    if icon then
        Graphics.CSurface.GL_BlitPixelImage(icon, lx - 8, ly - 10, ICON_SIZE, ICON_SIZE, 0,
            Graphics.GL_Color(1, 1, 1, 1), false)
        tx = lx + ICON_SIZE
    end
    local known = row.total ~= nil and row.total > 0
    local full = known and row.received >= row.total
    local tw = px + pw - 16 - tx
    ui.wrapped(12, tx, ly + 4, tw, row.locked and "dim" or (full and "good" or "text"), systemStatus(row))
    ly = ly + 4 + ui.lineCount(12, tw, systemStatus(row)) * ui.lineHeight(12, 16) + 4
    -- Then, a line each: where it stands on the ship, and what a store does with it.
    local notes = {}
    if row.run then
        local run = row.run
        if run.level >= run.cap then
            notes[#notes + 1] = { apT("dash.system.run.max", { level = run.level }), "text" }
        else
            notes[#notes + 1] = { apT("dash.system.run.level", { level = run.level, cap = run.cap }), "text" }
        end
    elseif inRun() then
        notes[#notes + 1] = { apT("dash.system.run.absent"), "dim" }
    end
    if row.locked and row.aboard then
        notes[#notes + 1] = { apT("dash.system.note.no_upgrade"), "warn" }
    elseif row.locked then
        notes[#notes + 1] = { apT("dash.system.note.refund"), "warn" }
    end
    for _, note in ipairs(notes) do
        ui.wrapped(10, tx, ly, tw, note[2], note[1])
        ly = ly + ui.lineCount(10, tw, note[1]) * ui.lineHeight(10, 14) + 2
    end
    ly = math.max(ly + 8, py + 32 + ICON_SIZE)

    -- Two columns: the levels by kind, with the bars' own marks, then the checks this system sends.
    local colW = math.floor((pw - 48) / 2)
    local rx = lx + colW + 16
    local top = ly
    label(lx, top, colW, "dash.system.levels")
    ly = top + 18
    for _, group in ipairs(levelGroups(row)) do
        local kind = LEVEL_KINDS[group.kind]
        if kind.fill then
            rect(lx, ly + 3, 14, 8, kind.tone)
        else
            outline(lx, ly + 3, 14, 8, kind.frame or "panel_edge", kind.frame and 2 or 1)
        end
        local range = group.from == group.to and apT("dash.system.lv.single", { a = group.from })
            or apT("dash.system.lv.span", { a = group.from, b = group.to })
        text(10, lx + 22, ly, 64, kind.tone == "dim" and "dim" or "text", range)
        local what = kind.key and apT(kind.key) or apT("dash.system.start", { n = group.to - group.from + 1 })
        local lines = ui.lineCount(10, colW - 92, what)
        ui.wrapped(10, lx + 92, ly, colW - 92, kind.tone, what)
        ly = ly + math.max(1, lines) * ui.lineHeight(10, 14) + 4
    end

    -- Right: what this system still waits for, by the items' own names (what a hint asks for), each with a
    -- button that asks the server; under it the checks it sends, one chip each (install, then a level).
    local cy = top
    label(rx, cy, colW, "dash.system.to_receive")
    cy = cy + 18
    local wanted = itemsToReceive(row)
    if #wanted == 0 then
        text(10, rx, cy, colW, "dim", apT("dash.system.nothing_left"))
        cy = cy + 18
    end
    local online = _G.apNetConnected ~= nil and apNetConnected()
    for _, item in ipairs(wanted) do
        local words = item.count > 1 and (item.name .. "  x" .. item.count) or item.name
        local button = { x = rx + colW - 58, y = cy - 1, w = 58, h = 20 }
        ui.wrapped(10, rx, cy + 2, colW - 66, "text", words)
        state.askTargets[#state.askTargets + 1] = item.name
        if online then link("ask:" .. #state.askTargets, button.x, button.y, button.w, button.h) end
        linkTone = nil
        ui.gameButton("dash.ask." .. item.name, button, apT("dash.system.hint"), false, not online, ui.FONT_BUTTON_SMALL)
        cy = cy + math.max(24, ui.lineCount(10, colW - 66, words) * ui.lineHeight(10, 14) + 6)
    end

    local chips, sentCount = {}, 0
    for key in pairs(((_G.apContractState or {}).locNames) or {}) do
        local id, tier = tostring(key):match("sys:([%a_]+):?(%d*)$")
        if id == row.id then
            local sent = sentCheck(key)
            local level = tonumber(tier)
            -- A per-ship Install check and the shared one read the same: one chip, sent when either is.
            local place = level or 1
            if chips[place] == nil then
                chips[place] = { level = level, sent = sent }
            else
                chips[place].sent = chips[place].sent or sent
            end
        end
    end
    local ordered = {}
    for _, chip in pairs(chips) do ordered[#ordered + 1] = chip end
    table.sort(ordered, function(p, q) return (p.level or 1) < (q.level or 1) end)
    for _, chip in ipairs(ordered) do if chip.sent then sentCount = sentCount + 1 end end
    if #ordered > 0 then
        cy = cy + 6
        label(rx, cy, colW, "dash.system.checks", { done = sentCount, total = #ordered })
        cy = cy + 18
        local cx = rx
        for _, chip in ipairs(ordered) do
            local word = chip.level and tostring(chip.level) or apT("dash.system.chip.install")
            local chipW = math.max(24, width(9, word) + 12)
            if cx + chipW > rx + colW then cx, cy = rx, cy + 24 end
            if chip.sent then
                rect(cx, cy, chipW, 18, "good")
            else
                outline(cx, cy, chipW, 18, "panel_edge", 1)
            end
            textCenter(9, cx + chipW / 2, cy + 3, chipW - 4, chip.sent and "ink" or "text", word)
            cx = cx + chipW + 4
        end
    end
end

-- The count on a label window, then the systems as the game's bottom bar shows them: SYSTEMS and SUBSYSTEMS,
-- bars of upgrades over each icon. The one pointed at (or clicked) is told in words in the window beside.
local function drawSystems(x, y, w, h)
    local rows, unlocked, reactor = systemRows()
    local topH = 64
    local bx, by, bw = pane(x, y, w, topH, "dash.systems.header", { done = unlocked, total = #rows })
    local note, noteTone = nil, "dim"
    if reactor > 0 then
        note, noteTone = apT("dash.systems.reactor", { n = reactor }), "good"
    elseif not inRun() then
        note = apT("dash.need_run")
    end
    if note then
        local titleW = width(ui.FONT_BUTTON, ui.upper(apT("dash.systems.header", { done = unlocked, total = #rows })))
        textRight(10, bx + bw - 12, by + 6, bw - titleW - 60, noteTone == "good" and "good" or "game_light", note)
    end
    local byId, placed = {}, {}
    for _, row in ipairs(rows) do byId[row.id] = row end
    local groups = { {}, {} }
    for index, ids in ipairs(SYSTEM_GROUPS) do
        for _, id in ipairs(ids) do
            if byId[id] then groups[index][#groups[index] + 1] = byId[id]; placed[id] = true end
        end
    end
    -- A system the game data has but the bar does not (a mod's own) joins the first group.
    for _, row in ipairs(rows) do
        if not placed[row.id] then groups[1][#groups[1] + 1] = row end
    end
    state.systemTargets = {}
    local top = y + topH - OVERLAP
    local bayH = math.floor((y + h - top + OVERLAP) / 2)
    systemBay(x, top, w, bayH, groups[1], "dash.systems.group.main")
    local lowTop = top + bayH - OVERLAP
    local subW = math.min(w, 2 * PANE_RIM + SYSTEM_COLUMN_W * math.max(1, #groups[2]) + 16)
    if #groups[2] > 0 then
        systemBay(x, lowTop, subW, bayH, groups[2], "dash.systems.group.sub")
    else
        subW = 0
    end
    local pointed = nil
    for index, id in ipairs(state.systemTargets) do
        local area = state.areas["system:" .. index]
        if area and hovered(area) then pointed = id end
    end
    local shown = byId[pointed or state.system or ""] or groups[1][1] or rows[1]
    if shown then
        systemDetail(x + subW - OVERLAP, lowTop, w - subW + OVERLAP, bayH, shown)
    end
end

-- The Checks page draws a category as a grid: one row per ship (or system), one box per sector,
-- fight, level or achievement, green once done. Pointing at a box tells what it is and what it gave.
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
    markFrame(box, { x = bx, y = by, w = bw, h = BOX_H })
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
        -- Nothing about the mouse: the boxes show it themselves when pointed at.
        if complete then text(10, x, y, w, "good", apT("dash.checks.all_done")) end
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
    -- An achievement says what it asks, in the game's own words.
    local achievement = #box.checks == 1 and tostring(box.checks[1].key):match("^ach:(.+)$")
    local desc = achievement and _G.apAchievementDesc and apAchievementDesc(achievement)
    if desc then
        ui.wrapped(9, x, y + 17, w, "dim", desc)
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
    local cardH = narrow and 114 or 128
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
                markFrame(box, area)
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
                ui.textCenterTwoLines(10, cx + cardW / 2, ry + cardH - (narrow and 50 or 46), cardW - 12, 13,
                    done and "good" or "text", box.text)
                local status = done and (contentOf(box.checks[1].key) or apT("dash.crew.done"))
                    or apT("dash.crew.waiting")
                -- Two lines of status end above the card's bar.
                ui.textCenterTwoLines(9, cx + cardW / 2, ry + cardH - (narrow and 25 or 28), cardW - 12, 11,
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
    markFrame(box, area)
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

-- The checks of one ship only (a ship clicked on the Ships page): its sectors, fights, victories, achievements and
-- the store slots it owns. What counts on any ship is left out.
local function focusBook(book, base)
    local kept = { total = 0, done = 0, byCategory = {} }
    for name, entry in pairs(book.byCategory) do
        local mine = { total = 0, done = 0, remaining = {}, sent = {} }
        for _, list in ipairs({ "remaining", "sent" }) do
            for _, check in ipairs(entry[list]) do
                local place = placeOf(check.key, check.name, name)
                if place.ship ~= nil and baseOf(place.ship) == base then
                    mine[list][#mine[list] + 1] = check
                    mine.total = mine.total + 1
                    if list == "sent" then mine.done = mine.done + 1 end
                end
            end
        end
        kept.byCategory[name] = mine
        kept.total, kept.done = kept.total + mine.total, kept.done + mine.done
    end
    return kept
end

local function drawChecks(x, y, w, h)
    local book = checkBook()
    if state.focus then book = focusBook(book, state.focus) end
    state.pointed = nil
    if book.total == 0 then
        local px, py, pw = pane(x, y, w, h, "dash.checks.title")
        text(12, px + 16, py + 32, pw - 32, "dim", apT("dash.checks.none"))
        return
    end
    -- Two windows: the categories on the left, the one chosen on the right.
    local x0, y0, w0, h0 = x, y, w, h
    local listPaneW = 284
    do
        local vx, vy, vw = pane(x0, y0, listPaneW, h0, "dash.checks.title", nil, false,
            state.focus and ui.upper(shipLabel(state.focus)) or nil)
        x, y = vx + 16, vy + 32
    end
    local listW = listPaneW - 2 * PANE_RIM - 24
    local rowH = 46
    local shown = {}
    for _, name in ipairs(CATEGORIES) do
        if book.byCategory[name].total > 0 then shown[#shown + 1] = name end
    end
    if state.wantCategory then
        for index, name in ipairs(shown) do
            if name == state.wantCategory then state.category = index end
        end
        state.wantCategory = nil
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
    if state.focus then
        -- Back to every ship, under the categories.
        local area = { x = x, y = y + #shown * (rowH + 6) + 6, w = listW, h = 30 }
        state.areas.unfocus = area
        local over = hovered(area)
        card(area.x, area.y, area.w, area.h, over and "hover" or "card")
        textCenter(10, area.x + math.floor(area.w / 2), area.y + 8, area.w - 20, over and "game_yellow" or "text",
            apT("dash.checks.all_ships"))
    end

    local category = shown[state.category]
    local current = book.byCategory[category]
    local outerX, outerW = x0 + listPaneW - OVERLAP, w0 - listPaneW + OVERLAP
    local vx, vy, vw, vh = pane(outerX, y0, outerW, h0, CATEGORY_TITLE[category])
    textRight(10, outerX + outerW - PANE_RIM - 10, y0 + PANE_RIM + 6, 170,
        current.done >= current.total and "good" or "game_light",
        apT("dash.checks.remaining", { n = #current.remaining }))
    -- The old card's room: 16 pixels in, the banner 42 down.
    local px, pw = vx, vw
    y, h = vy - 10, vh + 10

    local rows, flying = checkRows(current, category)
    local top = y + 42
    local shipBound = false
    for _, row in ipairs(rows) do shipBound = shipBound or row.ship ~= nil end
    if flying and shipBound and not state.focus then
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

local WAIT_TEXT = { cargo = "dash.waiting.cargo", store = "dash.waiting.store", augment = "dash.waiting.augment",
                    jump = "dash.waiting.jump", fight = "dash.waiting.fight" }

-- What waits to come aboard, the same item for the same reason once with its count: the Journal's mailbox.
local function journalWaiting()
    local list, byKey = {}, {}
    for _, item in ipairs(_G.apFillerWaitingItems and apFillerWaitingItems() or {}) do
        local key = tostring(item.label) .. "|" .. tostring(item.reason)
        if byKey[key] then
            byKey[key].count = byKey[key].count + 1
        else
            byKey[key] = { waiting = true, label = item.label, reason = item.reason, bp = item.bp, count = 1 }
            list[#list + 1] = byKey[key]
        end
    end
    return list
end

-- The real state of an item of the shop, for the Journal's hover: where its copy is, sold in stores or not, and
-- the run start menu. What the seed does not do is not said, and a copy from an earlier session is not known.
local function itemTipLines(bp, label, waiting)
    local lines = { { text = label, tone = "title" } }
    local st = _G.apShopItemState and apShopItemState(bp) or nil
    if st == nil then
        return lines
    end
    local reason = nil
    for _, item in ipairs(waiting) do
        if item.bp == bp then reason = item.reason break end
    end
    -- short: the same state in a few words, for the list a bundle's hover makes of its contents.
    if not st.deliver then
        lines[#lines + 1] = { text = apT("dash.tip.no_copy"), tone = "dim", short = apT("dash.tip.short.store") }
    elseif reason or st.copy == "waiting" then
        local why = apT(WAIT_TEXT[reason] or WAIT_TEXT.jump)
        lines[#lines + 1] = { text = apT("dash.tip.waiting", { reason = why }), tone = "warn",
                              short = apT("dash.tip.short.waiting", { reason = why }) }
    elseif st.copy == "aboard" then
        lines[#lines + 1] = { text = apT("dash.tip.aboard"), tone = "good", short = apT("dash.tip.short.aboard") }
    elseif st.copy == "none" then
        lines[#lines + 1] = { text = apT("dash.tip.none"), tone = "dim", short = apT("dash.tip.short.store") }
    end
    if st.sold then
        lines[#lines + 1] = { text = apT("dash.tip.store"), tone = "text", short = apT("dash.tip.short.store") }
    end
    local family = _G.apBlueprintFamily and apBlueprintFamily(bp) or nil
    if (family == "weapon" or family == "drone") and _G.apRunStartCopies then
        local need = apRunStartCopies()
        lines[#lines + 1] = st.copies >= need and { text = apT("dash.tip.menu.yes"), tone = "good" }
            or { text = apT("dash.tip.menu.count", { have = st.copies, n = need }), tone = "dim" }
    end
    return lines
end

-- A box of its own beside the mouse, kept on the screen: FTL's tooltip is hidden under the TAB.
local function drawTip(lines)
    local mx, my = mouse()
    local w = 300
    local h = 12
    for _, line in ipairs(lines) do
        local font = line.tone == "title" and 10 or 9
        line.h = ui.lineCount(font, w - 24, line.text) * ui.lineHeight(font, 14) + 2
        h = h + line.h
    end
    local x = math.min(mx + 16, 1280 - w - 8)
    local y = math.max(8, math.min(my + 16, 720 - h - 8))
    ui.window(x, y, w, h, "border")
    local ly = y + 7
    for _, line in ipairs(lines) do
        ui.wrapped(line.tone == "title" and 10 or 9, x + 12, ly, w - 24, line.tone, line.text)
        ly = ly + line.h
    end
end

local function drawJournal(x, y, w, h)
    local colW = math.floor((w + OVERLAP) / 2)
    local x0, y0, h0 = x, y, h
    -- Each column is a window: the old card's room is its well (16 pixels in, first line 32 down).
    local px, py, pw, ph = pane(x0, y, colW, h, "dash.journal.items")
    local tab = lastTitleTab
    local titleEnd = tab and (tab.x + tab.w + (tab.cut or 0)) or (px + 48 + width(12, apT("dash.journal.items")))
    x, y = px, py + 12
    local listH = ph - 42
    -- Long words (German, Italian, Portuguese) leave no room beside the title: the legend gets its own line on top.
    if not drawClassLegend(px + pw - 16, py - 1, px + pw - 16 - titleEnd - 8)
        and drawClassLegend(px + pw - 16, y + 18, pw - 32) then
        y, listH = y + 18, listH - 18
    end
    local history = _G.apReceivedHistory or {}
    local waiting = journalWaiting()
    local tip = nil
    if #history == 0 and #waiting == 0 then
        ui.wrapped(10, x + 16, y + 20, pw - 32, "dim", apT("dash.recent.none"))
    else
        -- A bundle lists what it brought, one line each, under its own name.
        local rows = {}
        -- On top, what was received but is not aboard yet, with the reason.
        if #waiting > 0 then
            rows[#rows + 1] = { heading = apT("dash.journal.waiting"), tone = "warn" }
            for _, item in ipairs(waiting) do rows[#rows + 1] = item end
        end
        local descriptors = (_G.apContractState or {}).itemDescriptors or {}
        -- This session, then what came while away, then before; no heading if this session brought nothing.
        local groups = { live = {}, away = {}, earlier = {} }
        for _, entry in ipairs(history) do
            local this = entry.session ~= sessionNo and "earlier" or (entry.away and "away" or "live")
            table.insert(groups[this], entry)
        end
        local ordered = {}
        local headed = #groups.live + #groups.away > 0 or #waiting > 0
        local HEADINGS = { live = "dash.journal.live", away = "dash.journal.away", earlier = "dash.journal.earlier" }
        for _, name in ipairs({ "live", "away", "earlier" }) do
            if headed and #groups[name] > 0 then
                ordered[#ordered + 1] = { heading = apT(HEADINGS[name]) }
            end
            -- The same item from the same player in a row: one line with its count, its bundle listed once.
            local last = nil
            for _, entry in ipairs(groups[name]) do
                if last and last.item == entry.item and last.sender == entry.sender then
                    last.count = last.count + 1
                else
                    last = { item = entry.item, sender = entry.sender, class = entry.class, flags = entry.flags,
                             count = 1, source = entry }
                    ordered[#ordered + 1] = last
                end
            end
        end
        for _, entry in ipairs(ordered) do
            rows[#rows + 1] = entry
            local descriptor = not entry.heading and descriptors[entry.item] or nil
            if descriptor and descriptor.k == "bundle" then
                -- Each by the game's own name, as the message that announced it: the seed's names are English.
                local names = descriptor.names or {}
                entry.members = {}
                for position, blueprint in ipairs(descriptor.bps or names) do
                    local display = names[position] or blueprint
                    local member = { member = _G.apBlueprintLabel and descriptor.bps
                        and apBlueprintLabel(blueprint, display) or tostring(display),
                        bp = descriptor.bps and blueprint or nil }
                    rows[#rows + 1] = member
                    entry.members[#entry.members + 1] = member
                end
            elseif descriptor and descriptor.k == "shop" and descriptor.bp then
                entry.bp = descriptor.bp
            end
        end
        scrollList("journal:items", { x = x + 16, y = y + 20, w = pw - 32, h = listH }, rows, 20,
            function(entry, rx, ry, rw)
                if entry.heading then
                    text(9, rx, ry + 4, rw, entry.tone or "title", ui.upper(entry.heading))
                    return
                end
                local over = hovered({ x = rx, y = ry, w = rw, h = 18 })
                if entry.waiting then
                    local reason = apT(WAIT_TEXT[entry.reason] or WAIT_TEXT.jump)
                    local name = entry.count > 1 and (entry.label .. " x" .. entry.count) or entry.label
                    -- The reason takes what the name leaves, not a fixed share: "aucun emplacement d'augmentation".
                    local room = math.max(math.floor(rw * 0.45), rw - 18 - width(10, name) - 12)
                    local reasonW = math.min(width(9, reason), room)
                    rect(rx + 6, ry + 6, 5, 5, "warn")
                    textRight(9, rx + rw, ry + 2, reasonW, "dim", reason)
                    text(10, rx + 18, ry, rw - 18 - reasonW - 8, over and "game_yellow" or "text", name)
                    if over then tip = itemTipLines(entry.bp, entry.label, waiting) end
                    return
                end
                if entry.member then
                    rect(rx + 6, ry + 7, 4, 4, "faint")
                    text(9, rx + 18, ry + 2, rw - 18, (over and entry.bp) and "game_yellow" or "dim", entry.member)
                    if over and entry.bp then tip = itemTipLines(entry.bp, entry.member, waiting) end
                    return
                end
                if over and entry.bp then
                    tip = itemTipLines(entry.bp, entry.item, waiting)
                elseif over and entry.members then
                    -- A bundle: each thing it brought, with where its copy is.
                    tip = { { text = entry.item, tone = "title" } }
                    for _, member in ipairs(entry.members) do
                        local lines = member.bp and itemTipLines(member.bp, member.member, waiting) or {}
                        -- One short state each: where its copy is, or sold in stores when there is none.
                        local first = lines[2]
                        tip[#tip + 1] = { text = first and apT("dash.tip.member", { item = member.member,
                                                                                    state = first.short })
                                              or member.member,
                                          tone = first and first.tone or "text" }
                    end
                end
                local senderW = 0
                if entry.sender and entry.sender ~= "" then
                    local sender = apT("dash.recent.from", { sender = entry.sender })
                    senderW = math.min(width(9, sender), math.floor(rw * 0.4))
                    textRight(9, rx + rw, ry + 2, senderW, "dim", sender)
                end
                text(10, rx, ry, rw - senderW - 8, classTone(entry.source or entry),
                    (entry.count or 1) > 1 and (entry.item .. " x" .. entry.count) or entry.item)
            end)
    end
    state.journalTip = tip

    local hx, hy, hw, hh = pane(x0 + colW - OVERLAP, y0, w - colW + OVERLAP, h0, "hud.hints")
    local hints = _G.apHintsForDisplay and apHintsForDisplay(200) or {}
    if #hints == 0 then
        ui.wrapped(10, hx + 16, hy + 32, hw - 32, "dim", apT("dash.hints.none"))
    else
        -- Location and item names are long: each hint gets two lines rather than an ellipsis.
        -- A hint on one of our own checks can be clicked: the Checks page shows where it is.
        local own = _G.apOwnSlotName and apOwnSlotName() or nil
        local names = ((_G.apContractState or {}).locNames) or {}
        scrollList("journal:hints", { x = hx + 16, y = hy + 32, w = hw - 32, h = hh - 42 }, hints, 34,
            function(hint, rx, ry, rw)
                local tone = "text"
                if hint.solo or (own ~= nil and tostring(hint.finder) == tostring(own)) then
                    for key, name in pairs(names) do
                        if name == hint.location then
                            state.hintTargets[#state.hintTargets + 1] = key
                            local area = { x = rx, y = ry - 2, w = rw, h = 32 }
                            state.areas["hint:" .. #state.hintTargets] = area
                            if hovered(area) then tone = "game_yellow" end
                            break
                        end
                    end
                end
                ui.wrapped(10, rx, ry, rw, tone, apHintLine(hint))
            end)
    end
    if tip then drawTip(tip) end
end

function apDashboardJournalTipForTesting()
    return state.journalTip
end

-- Unread chat lines past 99 show as 99+, so the button keeps its width.
local function tabTitle(index)
    local page = PAGES[index]
    local title = apT(PAGE_TITLE[page], { n = "" }):gsub("^%s+", "")
    local unread = page == "chat" and index ~= state.page and _G.apChatUnread and apChatUnread() or 0
    -- The Journal counts what waits to come aboard, like the chat its unread lines: the mailbox has something.
    if page == "journal" and _G.apFillerWaitingItems then
        unread = #apFillerWaitingItems()
    end
    if unread > 99 then unread = "99+" end
    return unread ~= 0 and (title .. " (" .. unread .. ")") or title
end

-- The text client: what to send on top, the server's lines below, newest first like the journal.
local function drawChat(x0, y0, w0, h0)
    -- One window: the line being typed in its slot on top, the server's lines under it.
    local vx, vy, vw, vh = pane(x0, y0, w0, h0, nil, nil, false, ui.upper(tabTitle(6)))
    local x, y, w = vx + 4, vy + 22, vw - 8
    local typed = state.chatInput
    local shown = typed ~= "" and typed or apT("chat.placeholder")
    local field = { x = x + 16, y = y + 16, w = w - 32, h = 24 }
    ui.gameSlot(field)
    x, y = x - 4, y + 10
    -- The end of a long line stays in view, where the cursor is.
    local room = w - 48
    local visible = shown
    while typed ~= "" and #visible > 1 and width(10, visible .. "_") > room do
        visible = visible:gsub("^[%z\1-\127\192-\255][\128-\191]*", "", 1)
    end
    text(10, field.x + 8, field.y + 5, field.w - 16, typed ~= "" and "text" or "dim",
        typed ~= "" and (visible .. "_") or visible)

    local listY = y + 44
    local listH = vy + vh - listY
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
        ui.wrapped(10, x + 16, listY + 14, w - 32, "dim", apT("chat.empty"))
    else
        scrollList("chat", { x = x + 16, y = listY + 12, w = w - 32, h = listH - 24 }, lines, 20,
            function(line, rx, ry, rw)
                text(10, rx, ry, rw, line.tone or "text", line.text)
            end)
    end
    if _G.apChatMarkRead then apChatMarkRead() end
end

-- Pages made of their own windows; the others are drawn in one window.
local WHOLE_PAGE = { overview = true, ships = true, systems = true, checks = true, journal = true, chat = true }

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

-- The page buttons stand one under the other in their own window, like the pause menu's, CLOSE apart at the
-- bottom; the logo and the name above it, free.
local function navButtons()
    local areas = {}
    local x, w = NAV.x + 30, NAV.w - 60
    for index = 1, #PAGES do
        areas[index] = { x = x, y = NAV.y + 30 + (index - 1) * NAV_STEP, w = w, h = NAV_BUTTON_H }
    end
    local last = areas[#PAGES]
    areas.close = { x = x, y = last.y + NAV_STEP + 12, w = w, h = NAV_BUTTON_H }
    return areas
end

local function navBottom()
    local close = navButtons().close
    return close.y + close.h + 30
end

local function drawTitle()
    local cx = NAV.x + math.floor(NAV.w / 2)
    if logo() then
        Graphics.CSurface.GL_BlitPixelImage(logo(), cx - LOGO_SIZE // 2, LOGO_Y, LOGO_SIZE, LOGO_SIZE, 0,
            Graphics.GL_Color(1, 1, 1, 1), false)
    end
    local title = ui.upper(apT("hud.title"))
    local font = width(ui.FONT_BUTTON_BIG, title) <= NAV.w - 8 and ui.FONT_BUTTON_BIG or ui.FONT_BUTTON
    textCenter(font, cx, LOGO_Y + LOGO_SIZE + 2, NAV.w - 8, "game_light", title)
end

local function drawNav()
    ui.gameWindow(NAV.x, NAV.y, NAV.w, navBottom() - NAV.y)
    local areas = navButtons()
    for index = 1, #PAGES do
        state.areas["tab:" .. index] = areas[index]
        ui.gameSlot(areas[index], true)
        ui.gameButton("dash.tab." .. index, areas[index], tabTitle(index), index == state.page)
    end
    state.areas.close = areas.close
    ui.gameSlot(areas.close, true)
    ui.gameButton("dash.close", areas.close, apT("dash.close"), false)
end

-- Under the buttons, what matters at a glance: who the player is online as, the ship flown and what is left
-- for it, checks waiting for the server.
local function drawSide()
    local status, tone, detail, detailFont = statusLine()
    -- The player's name (or the state in full) in the window, not on its label: there a long translation shrank
    -- until nobody could read it.
    local entries = { { font = detailFont or 9, text = detail, tone = "text", h = detailFont and 22 or nil } }
    local book = checkBook()
    if book.total > 0 then
        entries[#entries + 1] = { kind = "count", h = 44 }
    end
    local flying = flyingShip()
    if flying then
        entries[#entries + 1] = { font = 10, text = shipLabel(flying, true), tone = "title" }
        for _, row in ipairs(shipRows()) do
            if row.base == baseOf(flying) then
                entries[#entries + 1] = { text = row.remaining > 0
                    and apT("dash.ships.remaining", { n = row.remaining }) or apT("dash.ships.clear"),
                    tone = row.remaining > 0 and "dim" or "good" }
            end
        end
        local sector = currentSector()
        if sector then entries[#entries + 1] = { text = apT("dash.side.sector", { n = sector }), tone = "dim" } end
    end
    local waiting = _G.apPendingCheckCount and apPendingCheckCount() or 0
    if waiting > 0 then
        entries[#entries + 1] = { text = apT("hud.checks_waiting", { n = waiting }), tone = "warn" }
    end
    local inner = 12
    for _, entry in ipairs(entries) do inner = inner + (entry.h or 18) end
    local top = navBottom() - OVERLAP
    local h = math.min(SIDE_BOTTOM - top, PANE_RIM * 2 + PANE_LABEL_H + 6 + math.max(inner, 20))
    state.sideBottom = top + h
    if book.total > 0 then link("side", NAV.x, top, NAV.w, h) end
    local x, y, w = pane(NAV.x, top, NAV.w, h, nil, nil, false, status)
    if tone then rect(x + 14, y + 4, 8, 8, tone) end
    local lineY = y + 30
    for _, entry in ipairs(entries) do
        if entry.kind == "count" then
            local done = book.done >= book.total
            text(18, x + 12, lineY, w - 24, done and "good" or "text",
                apT("dash.checks.count", { done = book.done, total = book.total }))
            bar(x + 12, lineY + 30, w - 24, 4, book.done / book.total, done and "good" or "border")
        else
            text(entry.font or 9, x + 12, lineY, w - 24, entry.tone, entry.text)
        end
        lineY = lineY + (entry.h or 18)
    end
end

local function drawWindow()
    state.areas = {}
    state.shipTargets, state.hintTargets, state.askTargets = {}, {}, {}
    loadJournal()
    ui.hideGameTooltip()
    -- Darker than the pause menu: the game behind must not compete with the windows.
    rect(0, 0, 1280, 720, "ink", 0.95)
    drawTitle()
    drawNav()
    drawSide()
    local page = PAGES[state.page]
    if WHOLE_PAGE[page] then
        DRAW_PAGE[page](CONTENT.x, CONTENT.y, CONTENT.w, CONTENT.h)
    else
        -- One window holding the page, its name on the label.
        local title = apT(PAGE_TITLE[page], { n = "" }):gsub("^%s+", "")
        local px, py, pw, ph = pane(CONTENT.x, CONTENT.y, CONTENT.w, CONTENT.h, nil, nil, false, ui.upper(title))
        DRAW_PAGE[page](px + 16, py + 32, pw - 32, ph - 42)
    end
end


local function setOpen(value)
    if state.open == value then return end
    state.open = value
    -- A line left half-typed does not wait for the next opening, where a page key would add to it.
    state.chatInput, state.shift, state.ctrl = "", false, false
    -- One ship's checks are a look asked for once: the next opening shows them all again.
    if not value then state.focus, state.mark, state.system = nil, nil, nil end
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

function apDashboardSystemForTesting(id)
    state.system = id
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

-- The TAB's windows, lent to the other Archipelago screens (the start-of-run menu) so they look the same.
_G.apGameSkin = {
    pane = function(...) return pane(...) end,
    colours = function() return THEME_COLORS[themeName()] end,
}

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
end, MOUSE_PRIORITY)

script.on_internal_event(Defines.InternalEvents.ON_MOUSE_L_BUTTON_DOWN, function(x, y)
    if not state.open then
        return Defines.Chain.CONTINUE
    end
    x, y = apMousePosition(x, y)
    -- Under the small window on the left there is nothing but the dark: a click there is outside too.
    local onWindow = inside(CONTENT, x, y)
        or inside({ x = NAV.x, y = 0, w = NAV.w, h = state.sideBottom or 720 }, x, y)
    if not onWindow then
        setOpen(false)
        return Defines.Chain.PREEMPT
    end
    for name, area in pairs(state.areas) do
        if inside(area, x, y) then
            -- Several windows can open one page: "page:3:systems", "page:3:starts".
            local kind, index = name:match("^(%a+):(%d+)")
            if name == "close" then
                setOpen(false)
            elseif name == "deathlink" then
                apDeathLinkToggle()
            elseif kind == "tab" or kind == "page" then
                state.page, state.focus, state.mark = tonumber(index), nil, nil
            elseif kind == "cat" then
                state.category = tonumber(index)
            elseif kind == "go" then
                state.page, state.category, state.focus = 4, tonumber(index), nil
            elseif kind == "ship" then
                state.page, state.category, state.focus = 4, 1, state.shipTargets[tonumber(index)]
            elseif name == "side" then
                local flying = flyingShip()
                state.page, state.category, state.focus = 4, 1, flying and baseOf(flying) or nil
            elseif kind == "hint" then
                local key = state.hintTargets[tonumber(index)]
                local category = categoryOf(key)
                local place = placeOf(key, ((_G.apContractState or {}).locNames or {})[key], category)
                state.page, state.wantCategory, state.mark = 4, category, key
                state.focus = place.ship and baseOf(place.ship) or nil
            elseif name == "unfocus" then
                state.focus, state.category = nil, 1
            elseif kind == "filter" then
                toggleUnlockedOnly()
            elseif kind == "ask" then
                -- A hint for an item this system waits for: the server answers in the Chat page.
                local item = (state.askTargets or {})[tonumber(index)]
                if item and _G.apChatSend and apChatSend("!hint " .. item) and _G.apNotifyStatus then
                    apNotifyStatus(apT("dash.system.hint_sent", { name = item }))
                end
            elseif kind == "system" then
                local id = (state.systemTargets or {})[tonumber(index)]
                state.system = state.system ~= id and id or nil
            end
        end
    end
    return Defines.Chain.PREEMPT
end, MOUSE_PRIORITY)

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
end, MOUSE_PRIORITY)

-- The other buttons and the hover stop at the TAB too: a right click under it would refund an upgrade.
local function stopUnderTheWindow()
    return state.open and Defines.Chain.PREEMPT or Defines.Chain.CONTINUE
end
for _, name in ipairs({ "ON_MOUSE_L_BUTTON_UP", "ON_MOUSE_R_BUTTON_DOWN", "ON_MOUSE_R_BUTTON_UP", "GUI_MOUSE_MOVE" }) do
    if Defines.InternalEvents[name] then
        script.on_internal_event(Defines.InternalEvents[name], function(x, y)
            return stopUnderTheWindow()
        end, MOUSE_PRIORITY)
    end
end

script.on_init(function()
    setOpen(false)
    state.page, state.category, state.scroll = 1, 1, {}
end)

dashLog("dashboard loaded (TAB in a run or in the hangar)")
