local TAG = "[AP-menu] "

local function menuLog(message)
    log(TAG .. message)
end

local ui = apUi

local PANEL = { x = 190, y = 86, w = 900, h = 548 }
local COLUMN_GAP = 16
local COLUMN_TOP = 90
local COLUMN_BOTTOM = 70
local ROW_H = 46
local ICON_W = 64
local ROW_GAP = 5
local LIST_OFFSET = 38
local PAGER_H = 24
local DONE_BUTTON = { w = 220, h = 34 }
local CATEGORIES = { "weapon", "drone", "crew" }
-- With System Install, received systems that do not all fit get a fourth column: the player picks.
local ALL_CATEGORIES = { "weapon", "drone", "crew", "system" }
local COLUMN_KEYS = {
    weapon = "loadout.column.weapon", drone = "loadout.column.drone", crew = "loadout.column.crew",
    system = "loadout.column.system",
}
local EMPTY_KEYS = {
    weapon = "loadout.empty.weapon", drone = "loadout.empty.drone", crew = "loadout.empty.crew",
    system = "loadout.empty.system",
}
local SKILL_KEYS = {
    pilot = "crew.skill.pilot", engines = "crew.skill.engines", shields = "crew.skill.shields",
    weapons = "crew.skill.weapons", repair = "crew.skill.repair", combat = "crew.skill.combat",
}

local LOGO = "ap_logo.png"
local LOGO_SIZE = 30

local pending = false
local logoTexture = nil
local open = false
local resumed = false
-- sector_skip's extra pick: this menu came back for one more pick, until a pick is made or the menu is closed.
local extraPick = false
local taken = {}
local pages = {}
local hoveredEntry = nil

-- Kept in the run's save, so quitting to the main menu before choosing does not lose the menu.
local function remember(key, value)
    pcall(function() Hyperspace.playerVariables["ap_loadout_" .. key] = value end)
end

local function recalled(key)
    local ok, value = pcall(function() return Hyperspace.playerVariables["ap_loadout_" .. key] end)
    return ok and value == 1
end

-- A run started under another seed gets nothing from this one.
local function runCounts()
    local contract = _G.apContractState
    if _G.apRunMatchesSeed == nil or contract == nil or contract.connected ~= true then
        return true
    end
    return apRunMatchesSeed()
end

local function blueprintTitle(name, family)
    local ok, text = pcall(function()
        local blueprints = Hyperspace.Blueprints
        local bp = family == "weapon" and blueprints:GetWeaponBlueprint(name)
            or blueprints:GetDroneBlueprint(name)
        return bp.desc.title:GetText()
    end)
    if ok and type(text) == "string" and text ~= "" then
        return text
    end
    return _G.apHumaniseId and _G.apHumaniseId(name) or tostring(name)
end

-- What the game tells about a weapon or a drone: its power, and for a weapon its damage, shots, charge time
-- and missile use, plus the store's description. Read from the blueprint, nil when it cannot be read.
local function blueprintInfo(name, family)
    local ok, info = pcall(function()
        local blueprints = Hyperspace.Blueprints
        local bp = family == "weapon" and blueprints:GetWeaponBlueprint(name) or blueprints:GetDroneBlueprint(name)
        local result = { power = math.floor(tonumber(bp.power) or 0), text = bp.desc.description:GetText() }
        if family == "weapon" then
            result.damage = math.floor(tonumber(bp.damage.iDamage) or 0)
            result.shots = math.floor(tonumber(bp.shots) or 1)
            result.cooldown = math.floor((tonumber(bp.cooldown) or 0) + 0.5)
            result.missiles = math.floor(tonumber(bp.missiles) or 0)
        end
        return result
    end)
    return ok and info or nil
end

local function statsLine(entry, family)
    local info = entry.info
    if info == nil then
        return nil
    end
    local line = apT("loadout.power", { n = info.power })
    if family == "weapon" then
        line = line .. ", " .. apT(info.missiles > 0 and "loadout.weapon.missile" or "loadout.weapon.stats",
            { damage = info.damage, shots = info.shots, cooldown = info.cooldown })
    end
    return line
end

-- On the row there is only room for the power: the rest shows on hover.
local function shortStats(entry)
    return entry.info and apT("loadout.power", { n = entry.info.power }) or nil
end

local function crewLabel(entry)
    local race = _G.apRaceLabel and _G.apRaceLabel(entry.race) or entry.race
    if entry.skill ~= nil and SKILL_KEYS[entry.skill] ~= nil then
        return race .. ", " .. apT(SKILL_KEYS[entry.skill])
    end
    return race
end

-- run_start_copies: the copies a weapon, a drone or a crew member needs before the menu offers it; the expert
-- comes with one more. 2 for seeds from before the option.
function apRunStartCopies()
    local value = tonumber(_G.apSeedOption and apSeedOption("run_start_copies"))
    if value == nil then
        return 2
    end
    return math.max(1, math.min(3, math.floor(value)))
end

-- "twice" in the texts of the menu, as many times as the seed asks.
local TIMES_KEYS = { "loadout.times.1", "loadout.times.2", "loadout.times.3" }

function apRunStartTimes()
    return apT(TIMES_KEYS[apRunStartCopies()])
end

local function receivedCatalog()
    local catalog = { weapon = {}, drone = {}, crew = {}, system = {} }
    local inventory = _G.apInventory or {}
    local copies = apRunStartCopies()
    for _, name in ipairs(_G.apSystemInstallChoices and apSystemInstallChoices() or {}) do
        local old = _G.apSystemSwapOf and apSystemSwapOf(name)
        local label = old and apT("loadout.system.swap", { name = apSystemLabel(name), old = apSystemLabel(old) })
            or apSystemLabel(name)
        catalog.system[#catalog.system + 1] = { system = name, label = label }
    end
    for name, count in pairs(inventory.shopAvailability or {}) do
        if (tonumber(count) or 0) >= copies then
            local family = _G.apBlueprintFamily and _G.apBlueprintFamily(name)
            if family == "weapon" or family == "drone" then
                local list = catalog[family]
                list[#list + 1] = { bp = name, label = blueprintTitle(name, family),
                                    info = blueprintInfo(name, family) }
            end
        end
    end
    local seen = {}
    for race, state in pairs(inventory.crewProgress or {}) do
        if (tonumber(state.n) or 0) >= copies then
            local entry = { race = race, skill = state.n > copies and state.skill or nil }
            seen[tostring(race) .. "/" .. tostring(entry.skill)] = true
            catalog.crew[#catalog.crew + 1] = {
                race = entry.race, skill = entry.skill, label = crewLabel(entry),
            }
        end
    end
    for _, entry in ipairs(inventory.crew or {}) do
        local key = tostring(entry.race) .. "/" .. tostring(entry.skill)
        if not seen[key] then
            seen[key] = true
            catalog.crew[#catalog.crew + 1] = {
                race = entry.race, skill = entry.skill, label = crewLabel(entry),
            }
        end
    end
    for _, category in ipairs(ALL_CATEGORIES) do
        table.sort(catalog[category], function(a, b) return a.label < b.label end)
    end
    return catalog
end

local function catalogEmpty(catalog)
    return #catalog.weapon == 0 and #catalog.drone == 0 and #catalog.crew == 0 and #catalog.system == 0
end

local function categoriesShown(catalog)
    if #catalog.system > 0 or taken.system then
        return ALL_CATEGORIES
    end
    return CATEGORIES
end

local function uiFree()
    local ok, free = pcall(function()
        if Hyperspace.App.world.bStartedGame ~= true then return false end
        local gui = Hyperspace.App.gui
        return not (gui.choiceBoxOpen or gui.event_pause or gui.menu_pause)
    end)
    return ok and free == true
end

local function close(reason)
    if open then
        menuLog("menu closed: " .. reason)
    end
    -- sector_skip's extra pick ends with the menu, used or not: one that cannot be made must not come back at
    -- every beacon.
    extraPick = false
    open = false
    pending = false
    remember("open", 0)
    remember("extra", 0)
end

-- Laid out like the TAB: a window on top with the title and what to do, a window per column under it, their
-- glows overlapping, and the game's DONE button below. column is the dark well of a column's window.
local HEADER_H = 110
local OVERLAP = 4
local RIM = 20

local function geometry(categories)
    categories = categories or CATEGORIES
    local g = { columns = {} }
    g.header = { x = PANEL.x, y = PANEL.y, w = PANEL.w, h = HEADER_H }
    local paneW = math.floor((PANEL.w + OVERLAP * (#categories - 1)) / #categories)
    local paneY = PANEL.y + HEADER_H - OVERLAP
    local paneH = PANEL.h - HEADER_H + OVERLAP - DONE_BUTTON.h - 22
    for index, category in ipairs(categories) do
        local px = PANEL.x + (index - 1) * (paneW - OVERLAP)
        local x, y, w, h = px + RIM, paneY + RIM, paneW - 2 * RIM, paneH - 2 * RIM
        local pagerY = y + h - PAGER_H - 8
        g.columns[category] = {
            pane = { x = px, y = paneY, w = paneW, h = paneH },
            x = x, y = y, w = w, h = h,
            listY = y + LIST_OFFSET,
            previous = { x = x + 4, y = pagerY, w = 36, h = PAGER_H },
            next = { x = x + w - 40, y = pagerY, w = 36, h = PAGER_H },
        }
        g.perPage = math.floor((pagerY - (y + LIST_OFFSET) - 6) / (ROW_H + ROW_GAP))
    end
    g.done = {
        x = PANEL.x + math.floor((PANEL.w - DONE_BUTTON.w) / 2),
        y = PANEL.y + PANEL.h - DONE_BUTTON.h - 6,
        w = DONE_BUTTON.w, h = DONE_BUTTON.h,
    }
    return g
end

local function rowArea(column, row)
    return { x = column.x + 6, y = column.listY + (row - 1) * (ROW_H + ROW_GAP), w = column.w - 12, h = ROW_H }
end

function apLoadoutPoint(target, category, row)
    local g = geometry(categoriesShown(receivedCatalog()))
    if target == "done" then
        return g.done.x + g.done.w / 2, g.done.y + g.done.h / 2
    end
    local column = g.columns[category]
    local area = target == "row" and rowArea(column, row or 1) or column[target]
    return area.x + area.w / 2, area.y + area.h / 2
end

local function roomFor(category)
    if category ~= "weapon" and category ~= "drone" then
        return true
    end
    return _G.apEquipmentHasRoom == nil or apEquipmentHasRoom(category)
end

local function take(category, entry)
    if not roomFor(category) then
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("loadout.no_room", { name = entry.label }))
        end
        return
    end
    local succeeded, reason
    if category == "system" then
        succeeded = _G.apInstallChosenSystem ~= nil and apInstallChosenSystem(entry.system)
        if succeeded then
            menuLog("installed for this run: " .. entry.label)
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("loadout.taken", { name = entry.label }))
            end
            -- Several systems can come aboard: the column closes once no slot is left.
            if #(apSystemInstallChoices()) == 0 then
                taken.system = entry.label
            end
            return
        end
    elseif category == "crew" then
        succeeded, reason = _G.apRecruitCrew and _G.apRecruitCrew(entry.race, entry.skill)
    else
        succeeded = _G.apDeliverEquipment and _G.apDeliverEquipment(
            { kind = category, bp = entry.bp, display = entry.label, silent = true, chosen = true }) == true
    end
    if not succeeded then
        menuLog("cannot take " .. entry.label .. ": " .. tostring(reason))
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("loadout.refused", { name = entry.label }))
        end
        return
    end
    taken[category] = entry.label
    remember(category, 1)
    menuLog("taken for this run: " .. entry.label)
    if _G.apNotifyStatus then
        _G.apNotifyStatus(apT("loadout.taken", { name = entry.label }))
    end
    -- The sector skip gives one pick, not one per column.
    if extraPick then
        close("the extra pick is made")
        return
    end
    local systemsLeft = _G.apSystemInstallChoices and #(apSystemInstallChoices()) or 0
    if taken.weapon and taken.drone and taken.crew and systemsLeft == 0 then
        close("all three categories are taken")
    end
end

-- The store's description of the weapon or drone under the mouse, with its numbers, next to the pointer.
local INFO_W = 300

local function drawInfo(hovered)
    local x, y = ui.mouse()
    local text = hovered.entry.info and hovered.entry.info.text or ""
    local lines = text ~= "" and ui.lines(9, text, INFO_W - 44, 12) or {}
    local h = 40 + 40 + #lines * 13 + (#lines > 0 and 8 or 0)
    x = math.min(x + 16, 1280 - INFO_W - 8)
    y = math.min(y + 16, 720 - h - 8)
    ui.gameWindow(x, y, INFO_W, h)
    ui.gameWell(x + RIM, y + RIM, INFO_W - 2 * RIM, h - 2 * RIM)
    ui.text(10, x + 32, y + 28, INFO_W - 64, "title", hovered.entry.label)
    ui.text(9, x + 32, y + 46, INFO_W - 64, "good", hovered.stats)
    for index, line in ipairs(lines) do
        ui.text(9, x + 32, y + 62 + (index - 1) * 13, INFO_W - 64, "text", line)
    end
end

-- A received item in its slot, like the pause menu's buttons: yellow rim under the mouse, green once taken.
local function drawRow(category, entry, area, available, isChosen)
    local over = available and ui.hovered(area)
    -- The pause menu's slot, its light corners painted over: on the column's dark well they would show.
    ui.gameSlot({ x = area.x + 4, y = area.y + 4, w = area.w - 8, h = area.h - 8 })
    if isChosen or over then
        ui.outline(area.x + 1, area.y + 1, area.w - 2, area.h - 2, isChosen and "good" or "game_yellow", 2)
    end
    local alpha = (available or isChosen) and 1 or 0.4
    local iconX, iconY, iconH = area.x + 8, area.y + 4, area.h - 8
    if category == "weapon" then
        ui.weaponArt(entry.bp, iconX, iconY, ICON_W, iconH, alpha)
    elseif category == "drone" then
        ui.droneArt(entry.bp, iconX, iconY, ICON_W, iconH, alpha)
    elseif category == "system" then
        ui.systemIcon(entry.system, iconX, iconY, ICON_W, iconH, alpha)
    else
        ui.raceSprite(entry.race, iconX + (ICON_W - 70) / 2, area.y + (area.h - 70) / 2, 70, alpha)
    end
    local tone = isChosen and "good" or (over and "game_yellow" or (available and "text" or "dim"))
    local labelX, labelW = area.x + ICON_W + 12, area.w - ICON_W - 18
    local stats = (category == "weapon" or category == "drone") and statsLine(entry, category) or nil
    if stats then
        -- A long name takes two lines: the first one rises, the stats stay where they are.
        local tall = ui.width(10, entry.label) > labelW
        ui.textTwoLines(10, labelX, area.y + (tall and 4 or 8), labelW, 14, tone, entry.label)
        ui.text(9, labelX, area.y + (tall and 32 or 26), labelW, "dim", shortStats(entry))
    else
        ui.textTwoLines(10, labelX, area.y + 16, labelW, 14, tone, entry.label)
    end
    if ui.hovered(area) and stats then
        hoveredEntry = { entry = entry, stats = stats }
    end
end

local function draw()
    hoveredEntry = nil
    local catalog = receivedCatalog()
    local categories = categoriesShown(catalog)
    local g = geometry(categories)
    local skin = _G.apGameSkin
    ui.hideGameTooltip()
    -- Darker than the pause menu, as under the TAB: the ship behind must not compete with the windows.
    ui.rect(0, 0, 1280, 720, "ink", 0.9)

    local title = ui.upper(apT(extraPick and "loadout.title.extra" or "loadout.title"))
    local hx, hy, hw = skin.pane(g.header.x, g.header.y, g.header.w, g.header.h, nil, nil, false, title)
    if logoTexture == nil then
        local ok, texture = pcall(function() return Hyperspace.Resources:GetImageId(LOGO) end)
        logoTexture = (ok and texture) or false
    end
    local textX = hx + 16
    if logoTexture then
        Graphics.CSurface.GL_BlitPixelImage(logoTexture, textX, hy + 30, LOGO_SIZE, LOGO_SIZE,
            0, Graphics.GL_Color(1, 1, 1, 1), false)
        textX = textX + LOGO_SIZE + 12
    end
    ui.wrapped(10, textX, hy + 32, hx + hw - 16 - textX, "text",
        apT(extraPick and "loadout.hint.extra"
            or (#categories > #CATEGORIES and "loadout.hint.systems" or "loadout.hint")))

    for _, category in ipairs(categories) do
        local column = g.columns[category]
        local list = catalog[category]
        local chosen = taken[category]
        local box = column.pane
        skin.pane(box.x, box.y, box.w, box.h, nil, nil, false, ui.upper(apT(COLUMN_KEYS[category])), nil,
            chosen and "game_yellow" or nil)
        local badge = chosen and apT("loadout.chosen") or apT("loadout.count", { n = #list })
        if category == "system" and not chosen then
            badge = apT("loadout.free_slots", { n = apSystemFreeSlots and apSystemFreeSlots() or 0 })
        elseif #categories > #CATEGORIES and not chosen then
            -- Four columns leave no room for "N received": the number says it.
            badge = tostring(#list)
        end
        local titleW = ui.width(ui.FONT_BUTTON, ui.upper(apT(COLUMN_KEYS[category]))) + 40
        ui.textRight(9, column.x + column.w - 4, column.y + 10, math.max(20, column.w - titleW),
            chosen and "good" or "dim", badge)

        if #list == 0 then
            ui.wrapped(10, column.x + 10, column.listY, column.w - 20, "dim",
                apT(EMPTY_KEYS[category], { times = apRunStartTimes() }))
        else
            local total = math.ceil(#list / g.perPage)
            local page = math.min(pages[category] or 1, total)
            for row = 1, g.perPage do
                local entry = list[(page - 1) * g.perPage + row]
                if entry == nil then break end
                drawRow(category, entry, rowArea(column, row), chosen == nil and roomFor(category),
                    chosen ~= nil and entry.label == chosen)
            end
            if total > 1 then
                ui.gameButton("loadout.prev." .. category, column.previous, apT("loadout.previous"), false, page <= 1)
                ui.gameButton("loadout.next." .. category, column.next, apT("loadout.next"), false, page >= total)
                ui.textCenter(9, column.x + column.w / 2, column.previous.y + 6, column.w - 100, "dim",
                    apT("loadout.page", { n = page, total = total }))
            end
        end
    end

    ui.gameButton("loadout.done", g.done, apT("loadout.done"), false)
    if hoveredEntry then
        drawInfo(hoveredEntry)
    end
end

function apLoadoutOpen()
    return open
end

local function handleClick(x, y)
    local catalog = receivedCatalog()
    local categories = categoriesShown(catalog)
    local g = geometry(categories)
    if ui.inside(g.done, x, y) then
        close("finished by the player")
        return true
    end
    for _, category in ipairs(categories) do
        local column = g.columns[category]
        local list = catalog[category]
        local total = math.max(1, math.ceil(#list / g.perPage))
        if ui.inside(column.previous, x, y) then
            pages[category] = math.max(1, (pages[category] or 1) - 1)
            return true
        end
        if ui.inside(column.next, x, y) then
            pages[category] = math.min(total, (pages[category] or 1) + 1)
            return true
        end
        if not taken[category] then
            local page = math.min(pages[category] or 1, total)
            for row = 1, g.perPage do
                local entry = list[(page - 1) * g.perPage + row]
                if entry ~= nil and ui.inside(rowArea(column, row), x, y) then
                    take(category, entry)
                    return true
                end
            end
        end
    end
    return ui.inside(PANEL, x, y)
end

-- Said once a session: a seed starts empty for many runs, and the player only needs to learn it once.
local toldNothingYet = false
local function sayNothingYet()
    local contract = _G.apContractState
    if toldNothingYet or contract == nil or contract.connected ~= true then
        return
    end
    toldNothingYet = true
    if _G.apNotifyStatus then apNotifyStatus(apT("loadout.nothing_yet", { times = apRunStartTimes() })) end
end

function apLoadoutResetToldForTesting()
    toldNothingYet = false
end

script.on_init(function(newGame)
    taken = {}
    pages = {}
    open = false
    pending = newGame == true
    resumed = newGame == false
    extraPick = false
    if newGame then
        remember("open", 1)
        remember("extra", 0)
        for _, category in ipairs(CATEGORIES) do
            remember(category, 0)
        end
    end
end)

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager ~= nil and shipManager.iShipId ~= 0 then
        return Defines.Chain.CONTINUE
    end
    -- sector_skip: a sector skipped gives one more pick from the received items, at the next beacon.
    if _G.apLoadoutExtraPick then
        _G.apLoadoutExtraPick = false
        extraPick = true
        taken = {}
        pages = {}
        open = false
        pending = true
        remember("open", 1)
        remember("extra", 1)
        for _, category in ipairs(CATEGORIES) do
            remember(category, 0)
        end
        menuLog("one more pick for the sector skipped")
        return Defines.Chain.CONTINUE
    end
    close("first jump of the run")
    return Defines.Chain.CONTINUE
end)

script.on_internal_event(Defines.InternalEvents.ON_MOUSE_L_BUTTON_DOWN, function(x, y)
    -- Hidden behind the pause menu or an event, the menu must not catch their clicks.
    if not open or not uiFree() then
        return Defines.Chain.CONTINUE
    end
    local ok, consumed = pcall(handleClick, apMousePosition(x, y))
    if ok and consumed then
        return Defines.Chain.PREEMPT
    end
    return Defines.Chain.CONTINUE
end)

script.on_render_event(
    Defines.RenderEvents.GUI_CONTAINER,
    function() end,
    function()
        if resumed and uiFree() then
            resumed = false
            pending = recalled("open")
            extraPick = pending and recalled("extra")
            for _, category in ipairs(CATEGORIES) do
                taken[category] = recalled(category) or nil
            end
        end
        if pending and not open and uiFree() and runCounts() then
            if catalogEmpty(receivedCatalog()) then
                pending = false
                sayNothingYet()
            else
                open = true
                menuLog("start-of-run menu opened")
            end
        end
        if open and uiFree() then
            ui.override = _G.apGameSkin and apGameSkin.colours() or nil
            local ok, err = pcall(draw)
            ui.override = nil
            if not ok then
                close("render error: " .. tostring(err))
            end
        end
    end
)

menuLog("start-of-run menu loaded")
