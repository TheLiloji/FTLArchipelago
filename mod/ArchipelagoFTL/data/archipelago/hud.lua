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

local function summary(withoutChecks)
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

    return table.concat(parts, "   ")
end

function apSeedSummaryLine()
    return summary(true)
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
    local rules = difficulty and apT("hud.goal.difficulty", { difficulty = difficulty })
        or apT("hud.goal.difficulty.any")
    local archives = _G.apGoalArchives and _G.apGoalArchives() or nil
    if archives ~= nil then
        rules = rules .. "   " .. apT("hud.goal.archives",
            { done = math.min(archives, _G.apReceivedArchives and _G.apReceivedArchives() or 0), total = archives })
    end
    lines[#lines + 1] = { text = rules, tone = "dim" }

    local won = _G.apGoalWonWith and apGoalWonWith() or {}
    if #won > 0 and progress ~= nil and not progress.reached then
        lines[#lines + 1] = { text = apT("hud.goal.won", { ships = shipList(won) }), tone = "good" }
    end

    return {
        headline = headline,
        reached = progress ~= nil and progress.reached,
        lines = lines,
        done = progress and progress.done or 0,
        total = progress and progress.total or total,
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
local SCREEN_W = 1280
-- The goal sits in the left column too, under the title and above the connection panel: a window of the game
-- (light frame, dark well) as wide as the panel.
local GOAL = { x = 12, y = 144, w = 396 }
local GOAL_HEADER = 38
local GOAL_PAD = 12
local GOAL_FONTS = { 18, 12, 10 }
local GOAL_SUB_FONT = 10
local GOAL_SUB_H = 16

-- The home screen's title answers FTL's own: the game's logo and buttons on the right, Archipelago's on the
-- left, at the top of the left column (x 12 to 408). Logo and name side by side, on the same middle line, in a
-- window of the game like the goal and the connection panel under them, so they stand on a dark ground.
local TITLE_FONT = 63
local TITLE_SMALL_FONT = 62
local TITLE_WINDOW = { x = 12, y = 12, w = 396, h = 136 }
local LOGO = "ap_logo.png"
local LOGO_SIZE = 76
local LOGO_GAP = 14

local function atMainMenuHome()
    local ok, shown = pcall(function()
        return Hyperspace.App.menu.bOpen == true
    end)
    if not (ok and shown) then
        return false
    end
    return not (_G.apMenuSubScreen and _G.apMenuSubScreen())
end

local loadedLogo = nil

local function logo()
    if loadedLogo == nil then
        local ok, texture = pcall(function()
            return Hyperspace.Resources:GetImageId(LOGO)
        end)
        loadedLogo = (ok and texture) or false
    end
    return loadedLogo or nil
end

local function drawTitle()
    local ui = apUi
    ui.gameWindow(TITLE_WINDOW.x, TITLE_WINDOW.y, TITLE_WINDOW.w, TITLE_WINDOW.h)
    local well = ui.gameWellOf(TITLE_WINDOW)
    ui.gameWell(well.x, well.y, well.w, well.h)
    local middle = well.y + well.h / 2
    local texture = logo()
    local logoW = texture and (LOGO_SIZE + LOGO_GAP) or 0
    local title = ui.upper(apT("hud.title"))
    local font = TITLE_FONT
    if logoW + ui.width(font, title) > well.w - 24 then font = TITLE_SMALL_FONT end
    local titleW = math.min(ui.width(font, title), well.w - 24 - logoW)
    -- Logo and name centred together in the well, on its middle line (the button fonts draw ~4 px low).
    local left = math.floor(well.x + (well.w - logoW - titleW) / 2)
    if texture then
        Graphics.CSurface.GL_BlitPixelImage(texture, left, math.floor(middle - LOGO_SIZE / 2), LOGO_SIZE, LOGO_SIZE,
            0, Graphics.GL_Color(1, 1, 1, 1), false)
    end
    local textH = font == TITLE_FONT and 24 or 18
    ui.text(font, left + logoW, math.floor(middle - textH / 2) - 4, titleW, "game_light", title)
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

            _G.apGoalBoxBottom = nil
            local questionOpen = _G.apConnectQuestionOpen and apConnectQuestionOpen()
            if hasSeed() and not questionOpen then

                local goalText = apGoalText()
                if goalText ~= nil then
                    local goal, reached, subLines = goalText.headline, goalText.reached, goalText.lines
                    if _G.apAdvancedEditionOff and _G.apAdvancedEditionOff() then
                        subLines[#subLines + 1] = { text = apT("hud.advanced_off"), tone = "warn" }
                    end
                    local ui = apUi
                    local inner = GOAL.w - ui.GAME_RIM * 2 - 12
                    local goalFont = ui.fittingFont(GOAL_FONTS, inner, goal)
                    local lines = {}
                    for _, item in ipairs(subLines) do
                        for _, line in ipairs(ui.lines(GOAL_SUB_FONT, item.text, inner, 3)) do
                            lines[#lines + 1] = { text = line, tone = item.tone }
                        end
                    end
                    local wellH = GOAL_PAD + 24 + #lines * GOAL_SUB_H + GOAL_PAD
                    local height = GOAL_HEADER + wellH + ui.GAME_RIM
                    _G.apGoalBoxBottom = GOAL.y + height
                    ui.gameWindow(GOAL.x, GOAL.y, GOAL.w, height)
                    ui.gameHeader({ x = GOAL.x, y = GOAL.y, w = GOAL.w }, apT("dash.goal.title"))
                    local well = ui.gameWellOf({ x = GOAL.x, y = GOAL.y, w = GOAL.w, h = height }, GOAL_HEADER)
                    ui.gameWell(well.x, well.y, well.w, well.h)
                    local centre = well.x + well.w / 2
                    ui.textCenter(goalFont, centre, well.y + GOAL_PAD + (18 - goalFont) // 2, inner,
                        reached and "good" or "game_light", goal)
                    for index, item in ipairs(lines) do
                        ui.textCenter(GOAL_SUB_FONT, centre, well.y + GOAL_PAD + 26 + (index - 1) * GOAL_SUB_H,
                            inner, item.tone, item.text)
                    end
                end
            end

            if _G.apModBanner then
                apUi.text(9, 24, bottom + 4, 372, "dim", _G.apModBanner())
            end
            if _G.apDrawToasts and not (_G.apConnectQuestionOpen and apConnectQuestionOpen()) then
                pcall(apDrawToasts)
            end
        end)
    end
)

log(TAG .. "main menu title and goal loaded")
