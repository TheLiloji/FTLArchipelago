local TAG = "[AP-hud] "

local COLOR = {
    panel = { 0.08, 0.09, 0.12, 0.92 },
    border = { 0.59, 0.55, 0.86, 1.0 },
    title = { 0.72, 0.68, 0.92, 1.0 },
    text = { 0.88, 0.92, 0.86, 1.0 },
    dim = { 0.52, 0.55, 0.52, 1.0 },
    good = { 0.55, 0.80, 0.55, 1.0 },
    warn = { 0.85, 0.72, 0.42, 1.0 },
}

local function color(name)
    local c = COLOR[name]
    return Graphics.GL_Color(c[1], c[2], c[3], c[4])
end

local function hasSeed()
    local contract = _G.apContractState
    return contract ~= nil and contract.connected == true
end

local function snapshot()
    local inventory = _G.apInventory or {}
    local info = {
        ships = 0,
        systems = {},
        starts = {},
        reactor = 0,
        checks = _G.apCheckCount and _G.apCheckCount() or nil,
        connected = _G.apNetState and _G.apNetState.connected or false,
    }

    info.ships = #(inventory.ships or {})

    local caps = inventory.systemCaps or {}
    for _, system in ipairs((_G.apGameData and _G.apGameData.systems) or {}) do
        local count = caps[system.id] or 0
        local unlocked = count > 0
        if _G.apSystemUnlocked then
            unlocked = apSystemUnlocked(system.id)
        end
        info.systems[#info.systems + 1] = {
            name = (_G.apSystemLabel and _G.apSystemLabel(system.id)) or system.id,
            cap = count,
            received = math.max(0, count - 1),
            total = _G.apSystemCapTotal and _G.apSystemCapTotal(system.id) or nil,
            maxLevel = system.maxLevel,
            locked = not unlocked,
        }
        if unlocked then
            info.unlockedCount = (info.unlockedCount or 0) + 1
        end
    end
    info.unlockedCount = info.unlockedCount or 0
    info.systemTotal = #info.systems

    for name, count in pairs(inventory.startingUpgrades or {}) do
        if count and count > 0 then
            if name == "reactor" then
                info.reactor = count
            else
                info.starts[#info.starts + 1] = {
                    name = (_G.apSystemLabel and _G.apSystemLabel(name)) or name,
                    levels = count,
                }
            end
        end
    end
    table.sort(info.starts, function(a, b) return a.name < b.name end)

    return info
end

local function summaryParts(withoutChecks)
    local info = snapshot()
    local parts = {}

    if info.checks and not withoutChecks then
        parts[#parts + 1] = apT("hud.summary.checks",
            { done = info.checks.sent, total = info.checks.total })
    end
    parts[#parts + 1] = apT("hud.summary.ships", { count = info.ships })
    parts[#parts + 1] = apT("hud.summary.systems",
        { unlocked = info.unlockedCount or 0, total = info.systemTotal or #info.systems })

    local levels = 0
    for _, entry in ipairs(info.starts) do
        levels = levels + entry.levels
    end
    parts[#parts + 1] = apT("hud.summary.start_levels", { levels = levels })

    return parts
end

-- The seed's summary, piece by piece, for a window that puts them on more than one line.
function apSeedSummaryParts()
    return summaryParts(true)
end

local function shipList(layouts)
    local names = {}
    for _, layout in ipairs(layouts) do
        names[#names + 1] = _G.apShipLabel and apShipLabel(layout) or layout
    end
    return table.concat(names, ", ")
end

-- Shared by the main menu and the dashboard: a headline, then the rules in plain words.
function apGoalText()
    local seed = _G.apSeedSummary and _G.apSeedSummary() or nil
    local goal = seed and seed.goal or nil
    if goal == nil or goal.kind ~= "victories" then
        return nil
    end
    local total = goal.layouts and #goal.layouts or (goal.count or 1)
    local progress = _G.apGoalProgress and _G.apGoalProgress() or nil
    local lines = {}

    local headline
    if progress == nil or (progress.done == 0 and not progress.reached) then
        headline = apT("hud.goal", { n = total })
    elseif progress.reached then
        headline = apT("hud.goal.done", { done = progress.total })
    elseif progress.done >= progress.total and _G.apGoalArchivesMissing and apGoalArchivesMissing() > 0 then
        headline = apT("hud.goal.archives_missing", { n = apGoalArchivesMissing() })
    else
        headline = apT("hud.goal.progress", { done = progress.done, total = progress.total })
    end

    if goal.layouts ~= nil then
        lines[#lines + 1] = { text = apT("hud.goal.rule.layouts", { ships = shipList(goal.layouts) }), tone = "dim" }
    elseif total > 1 then
        lines[#lines + 1] = { text = apT(goal.by_ship and "hud.goal.rule.cruisers" or "hud.goal.rule"), tone = "dim" }
    end

    local difficulty = _G.apGoalDifficulty and _G.apGoalDifficulty() or nil
    lines[#lines + 1] = { text = difficulty and apT("hud.goal.difficulty", { difficulty = difficulty })
        or apT("hud.goal.difficulty.any"), tone = "dim" }

    local won = _G.apGoalWonWith and apGoalWonWith() or {}
    if #won > 0 and progress ~= nil and not progress.reached then
        lines[#lines + 1] = { text = apT("hud.goal.won", { ships = shipList(won) }), tone = "good" }
    end

    -- The two counts the goal is made of, each with its own gauge: victories, then the Archives when the seed
    -- asks for them.
    local archives = _G.apGoalArchives and _G.apGoalArchives() or nil
    local done = progress and progress.done or 0
    return {
        headline = headline,
        statement = apT("hud.goal", { n = total }),
        reached = progress ~= nil and progress.reached,
        lines = lines,
        done = done,
        total = progress and progress.total or total,
        archives = archives ~= nil and {
            done = math.min(archives, _G.apReceivedArchives and _G.apReceivedArchives() or 0), total = archives,
        } or nil,
    }
end

local TUTORIAL_W = 660
local TUTORIAL_H = 72
local TUTORIAL_Y = math.floor((720 - TUTORIAL_H) / 2)
local TUTORIAL_FONT = 24

function apDrawTutorialBanner()
    if not (_G.apTutorialRunning and apTutorialRunning()) or (_G.apPauseMenuOpen and apPauseMenuOpen()) then
        return
    end
    local title = apT("tutorial.blocked")
    local width = math.max(TUTORIAL_W,
        Graphics.freetype.easy_measureWidth(TUTORIAL_FONT, title) + 48)
    local left = math.floor((1280 - width) / 2)
    Graphics.CSurface.GL_DrawRect(left, TUTORIAL_Y, width, TUTORIAL_H, color("panel"))
    Graphics.CSurface.GL_DrawRectOutline(left, TUTORIAL_Y, width, TUTORIAL_H, color("warn"), 2)
    Graphics.CSurface.GL_SetColor(color("warn"))
    Graphics.freetype.easy_printCenter(TUTORIAL_FONT, 640, TUTORIAL_Y + 18, title)
end

script.on_render_event(
    Defines.RenderEvents.GUI_CONTAINER,
    function() end,
    function()
        if not (_G.apDashboardOpen and apDashboardOpen()) then
            pcall(apDrawTutorialBanner)
        end
    end
)

local SCREEN_H = 720

-- The home screen's left column answers FTL's own logo and buttons on the right: Archipelago's logo, free on
-- the background, its name under it in the game's title font, and under them one window (connection, or the
-- seed's state and goal, drawn by connect.lua). Nothing sits low on the left, where other mods draw (Multiverse's
-- band of planets). A click on the logo folds the window away, leaving one line of state under the name.
local COLUMN = { x = 12, w = 396 }
local CENTRE = COLUMN.x + COLUMN.w / 2
local LOGO = "ap_logo.png"
-- A dark rim under the logo (mod/tools/gen_logo_art.py), RIM_MARGIN/256 of the logo wider on each side: the
-- pastel circles stay apart from a bright menu picture (Multiverse's planet).
local LOGO_RIM = "ap_logo_rim.png"
local RIM_MARGIN = 32
local LOGO_SIZE = 116
local LOGO_Y = 10
local TITLE_FONT = 63
local TITLE_SMALL_FONT = 62
local TITLE_Y = LOGO_Y + LOGO_SIZE + 4
local TITLE_AREA = { x = CENTRE - 130, y = LOGO_Y, w = 260, h = TITLE_Y + 28 - LOGO_Y }
local FOLDED_LINE_Y = TITLE_Y + 34
-- Where the window under the title starts.
local STACK_TOP = TITLE_Y + 38
local FOLD_KEY = "ap_home_folded"

function apHomeStackTop()
    return STACK_TOP
end

function apHomeTitleArea()
    return TITLE_AREA
end

function apHomeFolded()
    local ok, value = pcall(function() return Hyperspace.metaVariables[FOLD_KEY] end)
    return ok and value == 1
end

function apHomeToggleFold()
    local folded = apHomeFolded()
    pcall(function() Hyperspace.metaVariables[FOLD_KEY] = folded and 0 or 1 end)
end

local function atMainMenuHome()
    local ok, shown = pcall(function()
        return Hyperspace.App.menu.bOpen == true
    end)
    if not (ok and shown) then
        return false
    end
    return not (_G.apMenuSubScreen and _G.apMenuSubScreen())
end

local loadedImages = {}

local function image(name)
    if loadedImages[name] == nil then
        local ok, texture = pcall(function()
            return Hyperspace.Resources:GetImageId(name)
        end)
        loadedImages[name] = (ok and texture) or false
    end
    return loadedImages[name] or nil
end

-- One line of state while the window is folded: a coloured mark, who is playing and the checks.
local function foldedLine()
    local ui = apUi
    local text, tone
    if _G.apSoloEnabled then
        text, tone = apT("dash.status.solo"), "good"
    elseif hasSeed() and _G.apNetConnected and apNetConnected() then
        text, tone = apT("dash.status.online", { slot = tostring(_G.apOwnSlotName and apOwnSlotName() or "?") }), "good"
    elseif hasSeed() then
        text, tone = apT("dash.status.offline"), "warn"
    else
        text, tone = apT("dash.status.noseed"), "dim"
    end
    local counts = hasSeed() and _G.apCheckCount and apCheckCount() or nil
    if counts and counts.total > 0 then
        text = text .. "   " .. apT("dash.checks.count", { done = counts.sent, total = counts.total })
    end
    local w = math.min(ui.width(10, text), COLUMN.w - 40)
    local left = math.floor(CENTRE - (w + 14) / 2)
    -- A dark strip like the notifications': the line stays readable over a bright menu picture (Multiverse).
    ui.rect(left - 10, FOLDED_LINE_Y - 4, w + 34, 22, "window", 0.75)
    ui.rect(left, FOLDED_LINE_Y + 3, 8, 8, tone)
    ui.text(10, left + 14, FOLDED_LINE_Y, w, "text", text)
end

local function drawTitle()
    local ui = apUi
    local over = ui.hovered(TITLE_AREA)
    local rim = image(LOGO_RIM)
    if rim then
        local margin = math.floor(LOGO_SIZE * RIM_MARGIN / 256 + 0.5)
        local size = LOGO_SIZE + 2 * margin
        Graphics.CSurface.GL_BlitPixelImage(rim, math.floor(CENTRE - size / 2), LOGO_Y - margin, size, size,
            0, Graphics.GL_Color(1, 1, 1, 1), false)
    end
    local texture = image(LOGO)
    if texture then
        Graphics.CSurface.GL_BlitPixelImage(texture, math.floor(CENTRE - LOGO_SIZE / 2), LOGO_Y, LOGO_SIZE, LOGO_SIZE,
            0, Graphics.GL_Color(1, 1, 1, 1), false)
    end
    -- Light like the game's own buttons, yellow under the mouse: it can be clicked.
    local title = ui.upper(apT("hud.title"))
    local font = ui.width(TITLE_FONT, title) <= COLUMN.w - 24 and TITLE_FONT or TITLE_SMALL_FONT
    -- A thick dark rim first, so the word stays readable over a bright planet (Multiverse's art).
    for dx = -3, 3 do
        for dy = -3, 3 do
            if (dx ~= 0 or dy ~= 0) and dx * dx + dy * dy <= 10 then
                ui.textCenter(font, CENTRE + dx, TITLE_Y + dy, COLUMN.w - 24, "ink", title)
            end
        end
    end
    ui.textCenter(font, CENTRE, TITLE_Y, COLUMN.w - 24, over and "game_yellow" or "game_light", title)
    if apHomeFolded() then
        foldedLine()
    end
end

local WELCOME_MARGIN = 10
local BANNER_STEP = 14

script.on_render_event(
    Defines.RenderEvents.MAIN_MENU,
    function() end,
    function()
        pcall(function()
            if not atMainMenuHome() then
                if _G.apNotifyPlaceRun then _G.apNotifyPlaceRun() end
                return
            end
            local bottom = SCREEN_H - WELCOME_MARGIN - BANNER_STEP
            pcall(drawTitle)
            if _G.apNotifyPlaceMenu then _G.apNotifyPlaceMenu() end
            if _G.apModBanner then
                apUi.text(9, 24, bottom + 4, 372, "dim", _G.apModBanner())
            end
            if _G.apDrawToasts and not (_G.apConnectQuestionOpen and apConnectQuestionOpen()) then
                pcall(apDrawToasts)
            end
        end)
    end
)

log(TAG .. "main menu title loaded")
