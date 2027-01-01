local DASH = { x = 16, y = 0, w = 1252, h = 714 }
local DASH_PAGES = { "overview", "ships", "systems", "checks", "journal" }

local function dashboardSeed()
    applySeed({
        goal = { kind = "victories", count = 3 },
        items = {},
        loc = {
            ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2",
            ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2",
            ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship",
            ["sys:shields"] = "Install Shields", ["crew:engi"] = "First Engi aboard",
        },
        links = { death = { enabled = true, trigger = "both", effect = "fire" },
                  energy = { enabled = false }, trap = { enabled = true } },
    })
end

local function openDashboard(page)
    if not apDashboardOpen() then apToggleHud() end
    apDashboardPage(page)
    sim.renderGui()
end

local function closeDashboard()
    if apDashboardOpen() then apToggleHud() end
end

local function overflowing()
    local out = {}
    for _, draw in ipairs(sim.draws) do
        local right = draw.x + (draw.maxWidth or 0)
        if draw.x < DASH.x or right > DASH.x + DASH.w or draw.y < DASH.y or draw.y > DASH.y + DASH.h then
            out[#out + 1] = draw.text
        end
    end
    return out
end

test("dashboard: every page stays inside the window, in every language", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.ships = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_HARD_2" }
    apRecordReceived("A very long item name that would not fit anywhere at all", "SomeoneWithALongName")
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        for _, page in ipairs(DASH_PAGES) do
            openDashboard(page)
            check(sim.errors == 0, code .. "/" .. page .. ": drawn without error")
            local out = overflowing()
            equals(#out, 0, code .. "/" .. page .. ": no text leaves the window (" .. tostring(out[1]) .. ")")
            check(#sim.draws > 5, code .. "/" .. page .. ": the page draws something")
        end
    end
    apLangSet("en", "test")
    closeDashboard()
end)

test("dashboard: TAB opens it in a run, pauses the game, and TAB closes it", function()
    sim.startRun(true)
    local gui = Hyperspace.App.gui
    gui.bPaused = false
    sim.keyDown(Defines.SDL.KEY_TAB)
    check(apDashboardOpen(), "TAB opens the dashboard")
    equals(gui.bPaused, true, "the game is paused behind it")
    sim.keyDown(Defines.SDL.KEY_TAB)
    check(not apDashboardOpen(), "TAB closes it")
    equals(gui.bPaused, false, "and the game resumes as it was")
end)

test("dashboard: the CLOSE button closes it", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 1 } })
    Hyperspace.App.gui.bPaused = false
    openDashboard(1)
    local close = apDashboardAreaForTesting("close")
    check(close ~= nil and sim.drawnText(apT("dash.close")), "the close button is drawn")
    for index = 1, 6 do
        local area = apDashboardAreaForTesting("tab:" .. index)
        check(area.y + area.h + 8 <= close.y, "it stands apart under the page buttons (" .. index .. ")")
    end
    sim.click(close.x + close.w / 2, close.y + close.h / 2)
    check(not apDashboardOpen(), "a click on it closes the dashboard")
    equals(Hyperspace.App.gui.bPaused, false, "and the game runs again")
end)

test("dashboard: a game already paused stays paused when it closes", function()
    sim.startRun(true)
    local gui = Hyperspace.App.gui
    gui.bPaused = true
    apToggleHud()
    apToggleHud()
    equals(gui.bPaused, true, "the player's own pause is kept")
end)

test("dashboard: arrows, digits and clicks on tabs change page; Esc and a click outside close", function()
    sim.startRun(true)
    dashboardSeed()
    openDashboard("overview")
    sim.keyDown(Defines.SDL.KEY_RIGHT)
    sim.renderGui()
    check(sim.drawnText(apT("dash.ships.header", { done = 0, total = 28 }):sub(1, 10)), "right arrow: ships page")
    sim.keyDown(Defines.SDL.KEY_LEFT)
    sim.keyDown(Defines.SDL.KEY_LEFT)
    sim.renderGui()
    check(sim.drawnText(apT("chat.empty")) or #apChatLines() > 0, "left arrow wraps around to the chat")
    sim.keyDown(Defines.SDL.KEY_LEFT)
    sim.renderGui()
    check(sim.drawnText(apT("dash.journal.items")), "and once more to the journal")
    sim.keyDown(Defines.SDL.KEY_4)
    sim.renderGui()
    check(sim.drawnText(apT("dash.cat.shop")), "4 opens the checks page")

    local tab = apDashboardAreaForTesting("tab:3")
    sim.click(tab.x + 10, tab.y + 10)
    sim.renderGui()
    check(sim.drawnText(apT("dash.systems.group.sub")), "a click on the third tab opens the systems page")

    sim.keyDown(Defines.SDL.KEY_ESCAPE)
    check(not apDashboardOpen(), "Esc closes it")
    openDashboard("overview")
    sim.click(130, 716)
    check(not apDashboardOpen(), "a click outside closes it, under the small window on the left")
end)

test("dashboard: the overview gathers the goal, the checks, the links and the latest items", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    dashboardSeed()
    apSendCheck("shop:1", "test")
    apRecordReceived("Burst Laser II", "Axel")
    openDashboard("overview")
    check(sim.drawnText("Defeat the Flagship 3 times"), "the goal and where it stands")
    check(sim.drawnText(apT("dash.checks.count", { done = 1, total = 6 })), "the checks sent out of the seed's")
    check(sim.drawnText("DeathLink") and sim.drawnText("TrapLink"), "the active links")
    check(not sim.drawnText("EnergyLink"), "and not the inactive one")
    check(sim.drawnText("Burst Laser II"), "the latest item")
    check(sim.drawnText(apT("dash.recent.from", { sender = "Axel" })), "with who sent it")
    closeDashboard()
end)

test("dashboard: without a seed the overview says so instead of zeros", function()
    apContractResetForTesting()
    sim.startRun(true)
    openDashboard("overview")
    check(sim.drawnText(apT("hud.no_seed")), "no seed loaded is stated")
    check(sim.drawnText(apT("dash.status.noseed")), "and the header agrees")
    closeDashboard()
end)

test("dashboard: the ships page shows the unlocked layouts and the checks left per class", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.header", { done = 1, total = 28 })), "one layout out of twenty-eight")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 2 })), "the Kestrel still has its two checks")
    check(sim.drawnText(apT("dash.ships.type", { letter = "C" })), "layouts are named by type")
    -- Each ship is a window named on its label; the one to play writes what is left in the text colour, a ship
    -- not received yet in the dim one.
    local textTone, dimTone = apDashboardToneForTesting("text"), apDashboardToneForTesting("dim")
    local kestrelLeft, otherLeft
    for _, draw in ipairs(sim.draws) do
        if draw.text == apT("dash.ships.remaining", { n = 2 }) then kestrelLeft = draw.color end
        if draw.text == apT("dash.ships.clear") then otherLeft = otherLeft or draw.color end
    end
    check(sim.drawnText(apShipLabel("PLAYER_SHIP_HARD")), "the Kestrel has its window, named")
    check(kestrelLeft ~= nil and math.abs(kestrelLeft.r - textTone[1]) < 0.01, "its checks left are in the text colour")
    check(otherLeft == nil or math.abs(otherLeft.r - dimTone[1]) < 0.01, "a ship not received stays dim")
    closeDashboard()
end)

local function clickArea(name)
    local area = apDashboardAreaForTesting(name)
    check(area ~= nil, "there is something to click: " .. name)
    if area then sim.click(area.x + math.floor(area.w / 2), area.y + math.floor(area.h / 2)) end
    sim.renderGui()
end

test("dashboard: a ship clicked shows its own checks, and every ship comes back from there", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    openDashboard("ships")
    clickArea("ship:1")
    equals(apDashboardPageForTesting(), "checks", "the checks page opens")
    check(sim.drawnText(apUi.upper(apShipLabel("PLAYER_SHIP_HARD"))), "named after the ship")
    check(sim.drawnText(apT("dash.cat.sector")), "with its sectors")
    check(not sim.drawnText(apT("dash.cat.shop")), "and nothing that counts on any ship")
    clickArea("unfocus")
    check(sim.drawnText(apT("dash.cat.shop")), "back to every ship")
    closeDashboard()
end)

test("dashboard: the overview's windows open their page, the small window the ship flown", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    -- Each window has its own area: two windows of one page must not share one (the last drawn took both).
    openDashboard("overview")
    local pairs_ = { { "page:2", "ships" }, { "page:3:systems", "systems" }, { "page:3:starts", "systems" },
                     { "page:4", "checks" }, { "page:5:hints", "journal" }, { "page:5:recent", "journal" } }
    if apDashboardAreaForTesting("page:5:archives") then pairs_[#pairs_ + 1] = { "page:5:archives", "journal" } end
    for _, pair in ipairs(pairs_) do
        openDashboard("overview")
        clickArea(pair[1])
        equals(apDashboardPageForTesting(), pair[2], pair[1] .. " opens " .. pair[2])
    end
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD"
    openDashboard("overview")
    clickArea("side")
    equals(apDashboardPageForTesting(), "checks", "the small window opens the checks")
    check(sim.drawnText(apUi.upper(apShipLabel("PLAYER_SHIP_HARD"))), "of the ship flown")
    closeDashboard()
end)

test("dashboard: with Ship Victories, a cruiser card counts the checks its layouts share", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 2, by_ship = true },
        items = {},
        loc = {
            ["cruiser:PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser: Reach sector 2",
            ["cruiser:PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser: Defeat the Flagship",
        },
    })
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 2 })), "the Kestrel still has its two cruiser checks")
    closeDashboard()
end)

test("dashboard: with sector locks, each ship card counts the Sector Passes of its layouts", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    _G.apInventory.passes = { PLAYER_SHIP_HARD = 1, PLAYER_SHIP_HARD_2 = 3 }
    openDashboard("ships")
    check(not sim.drawnText(apT("dash.ships.passes")),
        "a seed without sector locks says nothing of passes")
    closeDashboard()
    applySeed({ options = { sector_locks = 1 }, loc = { ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2" } })
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.passes")), "the card says what the numbers are")
    check(sim.drawnText(apT("dash.ships.type.passes_short", { letter = "A", n = 1 }))
        and sim.drawnText(apT("dash.ships.type.passes_short", { letter = "B", n = 2 }))
        and sim.drawnText(apT("dash.ships.type.passes_short", { letter = "C", n = 0 })),
        "the Kestrel's card: A 1/2, B capped at 2/2, C none")
    closeDashboard()
    _G.apInventory.passes = nil
    applySeed({})
end)

test("dashboard: the systems page tells locked, levels and head starts apart", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.systemCaps = { shields = 3, cloaking = 2 }
    _G.apInventory.blueprints = { shields = true }
    _G.apInventory.startingUpgrades = { shields = 1, reactor = 2 }
    openDashboard("systems")
    check(sim.drawnText(apT("dash.systems.header", { done = 1, total = 16 })),
        "one system unlocked out of sixteen: cloaking has a level but no blueprint")
    check(sim.drawnText(apT("dash.system.start", { n = 1 })), "the head start is shown on its system")
    check(sim.drawnText(apT("dash.systems.reactor", { n = 2 })), "and the reactor bonus in the header")
    equals(sim.systemStatus("teleporter"), apT("dash.system.locked"), "the others are locked")
    closeDashboard()
end)

test("dashboard: each system card shows FTL's icon, green once usable, grey while locked", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.systemCaps = { shields = 3, cloaking = 2 }
    _G.apInventory.blueprints = { shields = true }
    sim.images = {}
    openDashboard("systems")
    local drawn = {}
    for _, image in ipairs(sim.images) do
        if type(image.texture) == "table" then drawn[image.texture.name] = (drawn[image.texture.name] or 0) + 1 end
    end
    check(drawn["icons/s_shields_green1.png"], "shields, blueprint received: green")
    check(drawn["icons/s_cloaking_grey1.png"], "cloaking, a level but no blueprint: grey")
    local icons = 0
    for name in pairs(drawn) do
        if name:find("^icons/s_") then icons = icons + 1 end
    end
    equals(icons, 16, "one icon per system")
    closeDashboard()
end)

-- The colour a tone has in the dashboard's current look (the Multiverse build has its own).
local function sameColorTone(drawn, tone)
    local c = (_G.apUi or {}).COLOR and apUi.COLOR[tone]
    if _G.apGameName == "FTL Multiverse" and tone == "window" then
        c = { 0.05, 0.09, 0.17 }
    end
    return drawn ~= nil and c ~= nil and drawn.r == c[1] and drawn.g == c[2] and drawn.b == c[3]
end

local function boxDraw(value, color)
    for _, draw in ipairs(sim.draws) do
        if draw.text == value and draw.size == 9 and (color == nil or sameColorTone(draw.color, color)) then
            return draw
        end
    end
end

-- Points the mouse at a box of the checks grid and draws the page again.
local function pointAt(draw)
    Hyperspace.Mouse = { position = { x = draw.x + 2, y = draw.y + 3 } }
    sim.renderGui()
    Hyperspace.Mouse = nil
end

test("dashboard: the checks page draws a box per check, and pointing at one names it", function()
    sim.startRun(true)
    local loc = {}
    for i = 1, 60 do loc["shop:" .. i] = string.format("Archipelago Shop %02d", i) end
    loc["sys:shields"] = "Install Shields"
    loc["sys:shields:2"] = "Shields Level 2"
    applySeed({ items = {}, loc = loc })
    _G.apShopConfig.owners, _G.apShopConfig.sectors = nil, nil
    apSendCheck("shop:1", "test")
    openDashboard("checks")
    check(sim.drawnText(apT("dash.checks.remaining", { n = 59 })), "59 shop slots left")
    check(sim.drawnText(apT("dash.checks.any_ship")), "a shop sold anywhere has one row for any ship")
    check(boxDraw("2") ~= nil and boxDraw("60") ~= nil, "a box per slot, all of them on screen")
    check(not sim.drawnText("Archipelago Shop 02"), "names wait for the mouse")
    pointAt(boxDraw("2"))
    check(sim.drawnText("Archipelago Shop 02"), "pointing at a box names its check")

    local second = apDashboardAreaForTesting("cat:2")
    sim.click(second.x + 40, second.y + 10)
    sim.renderGui()
    check(sim.drawnText(apSystemLabel("shields")), "the systems category has a row per system")
    check(boxDraw("1") ~= nil and boxDraw("2") ~= nil, "with a box per level, the install first")
    closeDashboard()
end)

test("dashboard: a check done turns its box green and tells what it gave", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2",
                                    ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2" } })
    _G.apShopConfig.owners, _G.apShopConfig.sectors = nil, nil
    apShopGiftsConfigure({ { location = "shop:1", slot = "Axel", item = "Glaive Beam", kind = "useful" },
                           { location = "shop:2", slot = "Axel", item = "Hull Repair", kind = "filler" } })
    apSendCheck("shop:1", "test")
    openDashboard("checks")
    local done = boxDraw("1")
    check(done ~= nil and sameColorTone(done.color, "window"), "the box done is drawn on green")
    check(sameColorTone(boxDraw("2") and boxDraw("2").color, "text"), "the one left is not")
    pointAt(done)
    check(sim.drawnText(apT("dash.checks.gave", { item = "Glaive Beam", slot = "Axel" })),
        "a shop slot bought still says what it held and for whom")
    pointAt(boxDraw("2"))
    check(not sim.drawnText("Hull Repair"), "one not bought yet keeps its secret")
    closeDashboard()

    apSendCheck("shop:2", "test")
    openDashboard("checks")
    check(sim.drawnText(apT("dash.checks.all_done")), "a category all done says so")
    closeDashboard()
end)

test("dashboard: first crew members get a card each, with the race's sprite", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = { ["crew:engi"] = "First Engi aboard", ["crew:mantis"] = "First Mantis aboard" } })
    apSendCheck("crew:mantis", "test")
    sim.images = {}
    openDashboard("checks")
    check(sim.drawnText(apRaceLabel("engi")), "the card names the race as the game does")
    check(not sim.drawnText("First Engi aboard"), "not the English location name")
    local engi, mantis
    for _, image in ipairs(sim.images) do
        if image.texture.name == "people/engi_base.png" then engi = image end
        if image.texture.name == "people/mantis_base.png" then mantis = image end
    end
    check(engi ~= nil and mantis ~= nil, "each race shows its own sprite")
    check(engi ~= nil and engi.part[1] == 0 and engi.part[3] == 0 and engi.part[2] < 0.1,
        "only the first frame of the sheet")
    check(engi ~= nil and mantis ~= nil and engi.alpha < mantis.alpha, "a race not met yet is faded")
    check(sim.drawnText(apT("dash.crew.waiting")) and sim.drawnText(apT("dash.crew.done")),
        "each card says whether the race came aboard")
    closeDashboard()
end)

test("dashboard: Multiverse's eighteen races all fit on the crew page", function()
    sim.startRun(true)
    local loc = {}
    for _, race in ipairs({ "human", "engi", "energy", "mantis", "rock", "slug", "anaerobic", "crystal", "orchid",
                            "shell", "leech", "phantom", "spider", "lizard", "cognitive", "siren", "pony", "obelisk" }) do
        loc["crew:" .. race] = "First " .. race .. " aboard"
    end
    applySeed({ items = {}, loc = loc })
    sim.images = {}
    openDashboard("checks")
    local sprites = 0
    for _, image in ipairs(sim.images) do
        if tostring(image.texture.name):match("^people/") then sprites = sprites + 1 end
    end
    equals(sprites, 18, "every race on screen, no scrolling needed")
    check(#overflowing() == 0, "and nothing leaves the window")
    closeDashboard()
end)

local function imagesNamed(pattern)
    local found = {}
    for _, image in ipairs(sim.images) do
        if tostring(image.texture.name):match(pattern) then found[#found + 1] = image end
    end
    return found
end

test("dashboard: achievements show their game icon, faded until done", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = { ["ach:ACH_FULL_ARSENAL"] = "The Kestrel: Full Arsenal",
                                    ["ach:ACH_TOUGH_SHIP"] = "The Kestrel: Tough Little Ship",
                                    ["ach:ACH_BURNING"] = "Achievement: Burning" } })
    apSendCheck("ach:ACH_TOUGH_SHIP", "test")
    sim.images = {}
    openDashboard("checks")
    local function icon(id)
        local path = apGameData.achievementImages[id]
        for _, image in ipairs(sim.images) do
            if image.texture.name == path then return image end
        end
    end
    check(icon("ACH_FULL_ARSENAL") and icon("ACH_TOUGH_SHIP") and icon("ACH_BURNING"), "each achievement has its icon")
    check(icon("ACH_TOUGH_SHIP").alpha > icon("ACH_FULL_ARSENAL").alpha, "the one done is in full colour")
    check(sim.drawnText(apT("dash.checks.general")), "general achievements have their own card")
    check(#overflowing() == 0, "nothing leaves the window")
    sim.gameTexts.ACH_BURNING_name = "Pyromane"
    pointAt(icon("ACH_BURNING"))
    check(sim.drawnText("Pyromane"), "pointing at an achievement names it in the game's language")
    check(not sim.drawnText("Achievement: Burning"), "not with the seed's English location name")
    sim.gameTexts.ACH_BURNING_desc = "Have 5 systems on fire at once."
    pointAt(icon("ACH_BURNING"))
    check(sim.drawnText("Have 5 systems on fire at once."), "and says what it asks, in the game's words")
    sim.gameTexts.ACH_BURNING_name, sim.gameTexts.ACH_BURNING_desc = nil, nil
    closeDashboard()
end)

test("dashboard: the overview lists the flown ship's achievements left, with what they ask", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = { ["ach:ACH_FULL_ARSENAL"] = "The Kestrel: Full Arsenal",
                                    ["ach:ACH_TOUGH_SHIP"] = "The Kestrel: Tough Little Ship",
                                    ["ach:ACH_BURNING"] = "Achievement: Burning" } })
    apSendCheck("ach:ACH_TOUGH_SHIP", "test")
    sim.gameTexts.ACH_FULL_ARSENAL_name = "Full Arsenal"
    sim.gameTexts.ACH_FULL_ARSENAL_desc = "Have all 4 weapon slots full."
    sim.gameTexts.ACH_TOUGH_SHIP_desc = "Win a fight without your shields."
    sim.gameTexts.ACH_BURNING_desc = "Have 5 systems on fire at once."
    openDashboard("overview")
    check(sim.drawnText(apT("dash.run.achievement", { name = "Full Arsenal", desc = "Have all 4 weapon slots full." })),
        "the one left of the ship flown, with what it asks")
    check(not sim.drawnText("Win a fight without your shields."), "not the one done")
    check(not sim.drawnText("Have 5 systems on fire at once."), "nor a general one, which has its own page")
    check(#overflowing() == 0, "nothing leaves the window")
    for _, id in ipairs({ "ACH_FULL_ARSENAL", "ACH_TOUGH_SHIP", "ACH_BURNING" }) do
        sim.gameTexts[id .. "_name"], sim.gameTexts[id .. "_desc"] = nil, nil
    end
    closeDashboard()
end)

test("dashboard: victories show each layout's ship, in colour once won", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship",
                                    ["PLAYER_SHIP_HARD_2:victory"] = "Kestrel Cruiser B: Defeat the Flagship" } })
    apSendCheck("PLAYER_SHIP_HARD_2:victory", "test")
    sim.images = {}
    openDashboard("checks")
    local minis = imagesNamed("^customizeUI/miniship_")
    equals(#minis, 2, "one ship picture per layout")
    local a, b
    for _, image in ipairs(minis) do
        if image.texture.name == "customizeUI/miniship_player_ship_hard.png" then a = image end
        if image.texture.name == "customizeUI/miniship_player_ship_hard_2.png" then b = image end
    end
    check(a ~= nil and b ~= nil, "each layout shows its own picture")
    check(a ~= nil and b ~= nil and b.alpha > a.alpha, "the layout won is in full colour")
    check(sim.drawnText(apT("dash.ships.type", { letter = "B" })), "and its letter")
    closeDashboard()
end)

test("dashboard: a seed with one ship keeps its card a normal height", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship" } })
    local saved = _G.apGameData.ships
    _G.apGameData.ships = { { name = "PLAYER_SHIP_HARD", layouts = 1 } }
    sim.rects = {}
    openDashboard("ships")
    local tallest = 0
    for _, r in ipairs(sim.rects) do
        if r.w < DASH.w - 100 then tallest = math.max(tallest, r.h) end
    end
    _G.apGameData.ships = saved
    check(tallest <= 120, "no card stretched over the whole page (" .. tallest .. ")")
    closeDashboard()
end)

test("dashboard: rows go ship flown, then what counts on any ship, then the other ships", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = { ["sys:shields"] = "Install Shields",
                                    ["PLAYER_SHIP_CIRCLE:sys:cloaking"] = "Engi Cruiser: Install Cloaking",
                                    ["PLAYER_SHIP_HARD:sys:cloaking"] = "Kestrel Cruiser: Install Cloaking" } })
    openDashboard("checks")
    local y = {}
    for _, draw in ipairs(sim.draws) do
        for _, name in ipairs({ apShipLabel("PLAYER_SHIP_HARD"), apSystemLabel("shields"), apShipLabel("PLAYER_SHIP_CIRCLE") }) do
            if draw.text == name and draw.size == 10 and draw.x > DASH.x + 300 then y[name] = y[name] or draw.y end
        end
    end
    local kestrel, shields, engi = y[apShipLabel("PLAYER_SHIP_HARD")], y[apSystemLabel("shields")], y[apShipLabel("PLAYER_SHIP_CIRCLE")]
    check(kestrel and shields and engi and kestrel < shields and shields < engi,
        "Kestrel, then Shields, then the Engi Cruiser, whatever the names")
    closeDashboard()
end)

test("dashboard: the ships page shows each layout's picture, faded until unlocked", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    sim.images = {}
    openDashboard("ships")
    local a, b
    for _, image in ipairs(sim.images) do
        if image.texture.name == "customizeUI/miniship_player_ship_hard.png" then a = image end
        if image.texture.name == "customizeUI/miniship_player_ship_hard_2.png" then b = image end
    end
    check(a ~= nil and b ~= nil, "the Kestrel's layouts have their pictures")
    check(a ~= nil and b ~= nil and a.alpha > b.alpha, "the layout unlocked is in colour, the other faded")
    closeDashboard()
end)

test("dashboard: a category on the overview opens it on the checks page", function()
    sim.startRun(true)
    dashboardSeed()
    openDashboard("overview")
    local target
    for _, draw in ipairs(sim.draws) do
        if draw.text == apT("dash.cat.victory") then target = draw end
    end
    check(target ~= nil, "the victories are listed on the overview")
    sim.click(target.x + 4, target.y + 4)
    sim.renderGui()
    check(sim.drawnText(apT("dash.checks.remaining", { n = 1 })) and sim.drawnText(apT("dash.ships.type", { letter = "A" })),
        "the click opens the checks page on the victories")
    closeDashboard()
end)

test("dashboard: the ship flown comes first, with what is left for it and in this sector", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = {
        ["PLAYER_SHIP_CIRCLE:sector:2"] = "Engi Cruiser A: Reach sector 2",
        ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2",
        ["PLAYER_SHIP_HARD:sector:3"] = "Kestrel Cruiser A: Reach sector 3",
        ["PLAYER_SHIP_HARD_2:sector:2"] = "Kestrel Cruiser B: Reach sector 2",
        ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2", ["shop:3"] = "Archipelago Shop 3",
        ["shop:4"] = "Archipelago Shop 4",
    } })
    _G.apShopConfig.owners = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_CIRCLE" }
    _G.apShopConfig.sectors = 2
    openDashboard("checks")
    local kestrel = apShipLabel("PLAYER_SHIP_HARD")
    check(sim.drawnText(apT("dash.checks.ship", { ship = kestrel })), "the banner names the ship flown")
    check(sim.drawnText(apT("dash.checks.remaining", { n = 2 })), "the Kestrel has two shop slots left")
    check(sim.drawnText(apT("dash.checks.ship_sector", { n = 1 })), "one of them sold in this sector")
    local kestrelY, engiY
    for _, draw in ipairs(sim.draws) do
        if draw.text == kestrel then kestrelY = kestrelY or draw.y end
        if draw.text == apShipLabel("PLAYER_SHIP_CIRCLE") then engiY = engiY or draw.y end
    end
    check(kestrelY ~= nil and engiY ~= nil and kestrelY < engiY, "the ship flown is the first row")

    local sectors = apDashboardAreaForTesting("cat:2")
    sim.click(sectors.x + 40, sectors.y + 10)
    sim.renderGui()
    check(sim.drawnText(apT("dash.checks.ship", { ship = kestrel .. " A" })), "sectors are counted per layout")
    check(sim.drawnText(apT("dash.checks.remaining", { n = 2 })), "the layout A has two sectors left")
    check(sim.drawnText(kestrel .. " B"), "the layout B has its own row")
    apSendCheck("PLAYER_SHIP_HARD:sector:2", "test")
    apSendCheck("PLAYER_SHIP_HARD:sector:3", "test")
    sim.renderGui()
    check(sim.drawnText(apT("dash.checks.ship_clear")), "nothing left for this ship: the banner says so")
    _G.apShopConfig.owners, _G.apShopConfig.sectors = nil, nil
    closeDashboard()
end)

test("dashboard: a ship's checks left count its AP STORE packages too, as the Checks page does", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = {
        ["PLAYER_SHIP_CIRCLE:sector:2"] = "Engi Cruiser A: Reach sector 2",
        ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2",
        ["PLAYER_SHIP_HARD:sector:3"] = "Kestrel Cruiser A: Reach sector 3",
        ["PLAYER_SHIP_HARD_2:sector:2"] = "Kestrel Cruiser B: Reach sector 2",
        ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2", ["shop:3"] = "Archipelago Shop 3",
        ["shop:4"] = "Archipelago Shop 4",
    } })
    _G.apShopConfig.owners = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_CIRCLE" }
    _G.apShopConfig.sectors = 2
    _G.apInventory.ships = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_HARD_2", "PLAYER_SHIP_CIRCLE" }
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 5 })), "the Kestrel: three sectors and its two packages")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 3 })), "the Engi: one sector and its two packages")
    apSendCheck("shop:1", "test")
    sim.renderGui()
    check(sim.drawnText(apT("dash.ships.remaining", { n = 4 })) or sim.drawnText(apT("dash.ships.remaining", { n = 2 })),
        "a package bought leaves its ship's count")
    _G.apShopConfig.owners, _G.apShopConfig.sectors = nil, nil
    closeDashboard()
end)

test("dashboard: a ship's checks left count its ship achievements too, as the Achievements page does", function()
    sim.startRun(true)
    applySeed({ items = {}, loc = {
        ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2",
        ["PLAYER_SHIP_CIRCLE:sector:2"] = "Engi Cruiser A: Reach sector 2",
        ["ach:ACH_FULL_ARSENAL"] = "Achievement: Full Arsenal",
        ["ach:ACH_TOUGH_SHIP"] = "Achievement: Tough Little Ship",
        ["ach:ACH_IONED"] = "Achievement: I'm Ionized",
    } })
    _G.apInventory.ships = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_CIRCLE" }
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 3 })), "the Kestrel: one sector and its two achievements")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 2 })), "the Engi: one sector and its achievement")
    closeDashboard()
end)

test("dashboard: the journal keeps the items received, newest first, and the hints", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apReceivedHistory = {}
    apRecordReceived("First Item", nil)
    apRecordReceived("Second Item", "Axel")
    apHintReceived({ item = "Glaive Beam", location = "Archipelago Shop 2", solo = true })
    openDashboard("journal")
    local first, second
    for index, draw in ipairs(sim.draws) do
        if draw.text == "Second Item" then second = draw.y end
        if draw.text == "First Item" then first = draw.y end
    end
    check(second ~= nil and first ~= nil and second < first, "the newest item is on top")
    check(sim.drawnText("Glaive Beam"), "the hint is listed")
    -- It is one of our own checks: a click shows it on the Checks page, framed in yellow.
    clickArea("hint:1")
    equals(apDashboardPageForTesting(), "checks", "the hint opens the checks")
    check(sim.drawnText(apT("dash.cat.shop")), "on the shop")
    local yellow = apDashboardToneForTesting("game_yellow")
    local framed = false
    for _, line in ipairs(sim.outlines) do
        if line.color and math.abs(line.color.r - yellow[1]) < 0.01 and math.abs(line.color.b - yellow[3]) < 0.01
            and line.thickness == 2 then framed = true end
    end
    check(framed, "the hinted check is framed")
    closeDashboard()
end)

test("dashboard: a hint clicked frames its check on cards and pictures too, not only in a grid", function()
    local yellow = apDashboardToneForTesting("game_yellow")
    local function framed()
        for _, line in ipairs(sim.outlines) do
            if line.color and math.abs(line.color.r - yellow[1]) < 0.01 and math.abs(line.color.b - yellow[3]) < 0.01
                and line.thickness == 2 then return true end
        end
        return false
    end
    for _, case in ipairs({ { "First Engi aboard", "dash.cat.crew" },
                            { "Kestrel Cruiser A: Defeat the Flagship", "dash.cat.victory" } }) do
        sim.startRun(true)
        dashboardSeed()
        _G.apReceivedHistory = {}
        apHintsForgetSeed()
        apHintReceived({ item = "Glaive Beam", location = case[1], solo = true })
        openDashboard("journal")
        clickArea("hint:1")
        equals(apDashboardPageForTesting(), "checks", case[1] .. ": the hint opens the checks")
        check(framed(), case[1] .. ": its card is framed in yellow")
        closeDashboard()
    end
end)

test("dashboard: a bundle in the journal lists what it brought", function()
    sim.startRun(true)
    applySeed({ items = { ["Drone Bundle 2"] = { k = "bundle", bps = { "COMBAT_1", "DEFENSE_1" },
                                                 names = { "Combat Drone I", "Defense Drone I" }, c = "u" } } })
    _G.apReceivedHistory = {}
    apReceiveItem("Drone Bundle 2", "Axel")
    openDashboard("journal")
    local bundle, member
    for _, draw in ipairs(sim.draws) do
        if draw.text == "Drone Bundle 2" then bundle = draw end
        if draw.text == "Defense Drone I" then member = draw end
    end
    check(bundle ~= nil and member ~= nil, "the bundle and its drones are listed")
    check(bundle ~= nil and member ~= nil and member.y > bundle.y and member.x > bundle.x,
        "each drone under the bundle, set in")
    check(sim.drawnText("Combat Drone I"), "every one of them")
    closeDashboard()
end)

local function journalTitleDraw(n)
    for _, draw in ipairs(sim.draws) do
        local value = tostring(draw.text or "")
        if value:lower():find("journal", 1, true) and value:find("(" .. n .. ")", 1, true) then return draw end
    end
end

local function tipText(tip)
    local parts = {}
    for _, line in ipairs(tip or {}) do parts[#parts + 1] = line.text end
    return table.concat(parts, " | ")
end

local function pointAtText(value)
    for _, draw in ipairs(sim.draws) do
        if draw.text == value then
            Hyperspace.Mouse = { position = { x = draw.x + 4, y = draw.y + 4 } }
            sim.renderGui()
            local tip = apDashboardJournalTipForTesting()
            Hyperspace.Mouse = nil
            return tip
        end
    end
end

test("journal: what waits to come aboard is listed on top with why, the tab counts it, a bundle tells each state", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    applySeed({ items = { ["Weapon Bundle 11"] = { k = "bundle", bps = { "LASER_BURST_3", "MISSILES_2" },
                                                   names = { "Burst Laser Mark III", "Artemis Missiles" }, c = "u" } } })
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    _G.apReceivedHistory = {}
    sim.slots.weapon = 0
    sim.cargoCap = 4
    sim.cargo = { "BEAM_2", "BEAM_2", "BEAM_2", "BEAM_2" }
    apReceiveItem("Weapon Bundle 11", "Axel")
    sim.tick(240)
    sim.jumpArrive()
    sim.tick(240)
    local laser = apBlueprintLabel("LASER_BURST_3", "Burst Laser Mark III")
    openDashboard("checks")
    check(journalTitleDraw(2) ~= nil, "the Journal's tab counts the two waiting, like the chat its unread lines")
    openDashboard("journal")
    check(sim.drawnText(apUi.upper(apT("dash.journal.waiting"))), "the Journal has its waiting part")
    check(sim.drawnText(apT("dash.waiting.cargo")), "with the reason: slots and cargo full")
    local tip = pointAtText(laser)
    check(tip ~= nil, "pointing at a waiting item shows its state")
    local said = tipText(tip)
    check(said:find(apT("dash.tip.waiting", { reason = apT("dash.waiting.cargo") }), 1, true) ~= nil,
        "its copy waits, and why (" .. said .. ")")
    check(said:find(apT("dash.tip.store"), 1, true) ~= nil, "it is sold in stores")
    check(said:find(apT("dash.tip.menu.count", { have = 1, n = apRunStartCopies() }), 1, true) ~= nil,
        "and how far it is from the run start menu")
    tip = pointAtText("Weapon Bundle 11")
    said = tipText(tip)
    check(said:find(apT("dash.tip.member", { item = laser, state = apT("dash.tip.short.waiting",
        { reason = apT("dash.waiting.cargo") }) }), 1, true) ~= nil,
        "the bundle lists each thing it brought with its state, in a few words (" .. said .. ")")
    sim.cargo = {}
    sim.cargoCap = 999
    sim.slots.weapon = 4
    sim.jumpArrive()
    sim.tick(240)
    openDashboard("journal")
    check(not sim.drawnText(apUi.upper(apT("dash.journal.waiting"))), "once aboard, nothing waits")
    check(journalTitleDraw(2) == nil and journalTitleDraw(1) == nil, "and the tab has no count")
    said = tipText(pointAtText(laser))
    check(said:find(apT("dash.tip.aboard"), 1, true) ~= nil, "the item now says its copy came aboard (" .. said .. ")")
    closeDashboard()
end)

test("journal: after SAVE + QUIT and CONTINUE, a copy aboard still says so and the bundle is not announced again", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    applySeed({ items = { ["Weapon Bundle 12"] = { k = "bundle", bps = { "LASER_BURST_3", "MISSILES_2", "BEAM_2" },
        names = { "Burst Laser Mark III", "Artemis Missiles", "Halberd Beam" }, c = "u" } } })
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    apShopForgetSeed()
    apShopForgetOwed(apSeedFingerprint())
    apFillerResetForTesting()
    _G.apReceivedHistory = {}
    sim.slots.weapon = 0
    sim.cargoCap = 4
    sim.cargo = { "BEAM_1", "BEAM_1", "BEAM_1" }
    apReceiveItem("Weapon Bundle 12", "Axel", false, 5)
    sim.tick(240)
    sim.jumpArrive()
    sim.tick(240)
    local aboardBp = sim.cargo[4]
    check(aboardBp ~= nil and #sim.cargo == 4, "one copy came aboard, in the cargo")
    equals(#apFillerWaitingItems(), 2, "the two others wait")
    local names = { LASER_BURST_3 = "Burst Laser Mark III", MISSILES_2 = "Artemis Missiles", BEAM_2 = "Halberd Beam" }
    local aboardLabel = apBlueprintLabel(aboardBp or "LASER_BURST_3", names[aboardBp or "LASER_BURST_3"])

    -- SAVE + QUIT closes FTL. At the next launch the bundle, still waiting, is sent again as new.
    apFillerResetForTesting()
    apShopForgetSeed()
    apNotifyResetForTesting()
    local unlocked = 0
    local restore = stub("apNotifyUnlocked", function() unlocked = unlocked + 1 end)
    sim.started = false
    apReceiveItem("Weapon Bundle 12", "Axel", false, 5)
    sim.tick(240)
    sim.startRun(false)
    sim.tick(240)
    sim.jumpArrive()
    sim.tick(240)
    restore()
    equals(unlocked, 0, "its items are not announced as sold in stores a second time")
    local copies = 0
    for _, bp in ipairs(sim.cargo) do if bp == aboardBp then copies = copies + 1 end end
    for _, w in ipairs(sim.equipped.weapon) do if w == aboardBp then copies = copies + 1 end end
    equals(copies, 1, "the copy already aboard is not given twice")
    equals(#apFillerWaitingItems(), 2, "the two others still wait, none lost")
    openDashboard("journal")
    local said = tipText(pointAtText(aboardLabel))
    check(said:find(apT("dash.tip.aboard"), 1, true) ~= nil, "the copy aboard still says it came aboard (" .. said .. ")")
    check(said:find(apT("dash.tip.short.store"), 1, true) == nil or said:find(apT("dash.tip.aboard"), 1, true) ~= nil,
        "not only sold in stores")
    said = tipText(pointAtText("Weapon Bundle 12"))
    check(said:find(apT("dash.tip.member", { item = aboardLabel, state = apT("dash.tip.short.aboard") }), 1, true) ~= nil,
        "the bundle says it too (" .. said .. ")")
    check(said:find(apT("dash.tip.short.waiting", { reason = apT("dash.waiting.cargo") }), 1, true) ~= nil,
        "and that the others wait (" .. said .. ")")
    closeDashboard()
    sim.cargo = {}
    sim.cargoCap = 999
end)

test("journal: the reason an item waits is never cut when its name leaves room, in every language", function()
    sim.startRun(true)
    local restore = stub("apFillerWaitingItems", function()
        return { { bp = "BACKUP_DNA", label = "Backup DNA", reason = "augment" },
                 { bp = "BEAM_2", label = "Halberd", reason = "store" },
                 { bp = "BEAM_1", label = "Pike", reason = "cargo" } }
    end)
    -- About 7 pixels a letter, like FTL's small font: the fake's 4 would hide the cut.
    local measure = Graphics.freetype.easy_measureWidth
    Graphics.freetype.easy_measureWidth = function(size, text) return #tostring(text) * 7 end
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        openDashboard("journal")
        for _, key in ipairs({ "dash.waiting.augment", "dash.waiting.store", "dash.waiting.cargo" }) do
            check(sim.drawnText(apT(key)), code .. ": " .. apT(key) .. " drawn whole")
        end
        closeDashboard()
    end
    Graphics.freetype.easy_measureWidth = measure
    apLangSet("en", "test")
    restore()
end)

test("journal: with no copy handed out by the seed, the hover says so and that it is sold in stores", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    applySeed({ items = { ["Weapon Bundle 11"] = { k = "bundle", bps = { "LASER_BURST_3", "MISSILES_2" },
                                                   names = { "Burst Laser Mark III", "Artemis Missiles" }, c = "u" } } })
    apShopConfigure({ mode = "rarity_boost", deliver = false, baseline = {} })
    _G.apReceivedHistory = {}
    apReceiveItem("Weapon Bundle 11", "Axel")
    sim.tick(240)
    openDashboard("journal")
    local said = tipText(pointAtText(apBlueprintLabel("MISSILES_2", "Artemis Missiles")))
    check(said:find(apT("dash.tip.no_copy"), 1, true) ~= nil, "no copy with this seed (" .. said .. ")")
    check(said:find(apT("dash.tip.store"), 1, true) ~= nil, "sold in stores")
    closeDashboard()
end)

test("dashboard: a bundle's contents read with the game's names, as the message that announced them", function()
    sim.startRun(true)
    sim.resetBlueprints()
    sim.rarityFor("COMBAT_1", 2).title = sim.textString("Drone de combat I")
    applySeed({ items = { ["Drone Bundle 2"] = { k = "bundle", bps = { "COMBAT_1", "DEFENSE_1" },
                                                 names = { "Combat Drone I", "Defense Drone I" }, c = "u" } } })
    _G.apReceivedHistory = {}
    apReceiveItem("Drone Bundle 2", "Axel")
    openDashboard("journal")
    check(sim.drawnText("Drone de combat I"), "the game's name, in the game's language")
    check(not sim.drawnText("Combat Drone I"), "not the seed's English name")
    check(sim.drawnText("Defense Drone I"), "a name the game doesn't give keeps the seed's")
    closeDashboard()
    sim.resetBlueprints()
end)

test("dashboard: a delivered item goes into the journal, a replayed one does not", function()
    sim.startRun(true)
    applySeed({ items = { ["50 Scrap"] = { k = "filler", res = "scrap", n = 50 } } })
    _G.apReceivedHistory = {}
    apReceiveItem("50 Scrap", "Axel")
    apReceiveItem("50 Scrap", "Axel", true)
    equals(#_G.apReceivedHistory, 1, "only the new item is recorded")
    equals(_G.apReceivedHistory[1].sender, "Axel", "with its sender")
end)

local function drawnColor(value)
    for _, draw in ipairs(sim.draws) do
        if draw.text == value then return draw.color end
    end
end

local function sameColor(drawn, tone)
    local c = apDashboardToneForTesting(tone) or ((_G.apUi or {}).COLOR and apUi.COLOR[tone])
    return drawn ~= nil and c ~= nil and drawn.r == c[1] and drawn.g == c[2] and drawn.b == c[3]
end

test("dashboard: the journal colours each item by its Archipelago class, guessed for an older seed", function()
    sim.startRun(true)
    applySeed({ items = {
        ["Kestrel Key"] = { k = "ship", ship = "PLAYER_SHIP_HARD", c = "p" },
        ["Glaive Beam"] = { k = "weapon", bp = "BEAM_3", c = "u" },
        ["Breach Trap"] = { k = "trap", eff = "breach", c = "t" },
        ["50 Scrap"] = { k = "filler", res = "scrap", n = 50, c = "f" },
        ["Old Archive"] = { k = "archive" },
        ["Old Trap"] = { k = "trap", eff = "fire" },
    } })
    _G.apReceivedHistory = {}
    for _, name in ipairs({ "Kestrel Key", "Glaive Beam", "Breach Trap", "50 Scrap", "Old Archive", "Old Trap" }) do
        apReceiveItem(name, "Axel")
    end
    -- The beam comes aboard at the next beacon: until then the Journal also lists it as waiting, on top.
    sim.jumpArrive()
    sim.tick(240)
    openDashboard("journal")
    check(sameColor(drawnColor("Kestrel Key"), "good"), "progression is green")
    check(sameColor(drawnColor("Glaive Beam"), "useful"), "useful is blue")
    check(sameColor(drawnColor("Breach Trap"), "bad"), "a trap is red")
    check(sameColor(drawnColor("50 Scrap"), "dim"), "filler is grey")
    check(sameColor(drawnColor("Old Archive"), "good"), "a seed without classes: an archive reads as progression")
    check(sameColor(drawnColor("Old Trap"), "bad"), "and a trap as a trap")
    check(sim.drawnText(apT("dash.class.t")), "the colours are explained on the page")
    closeDashboard()
end)

test("journal: the colour legend shows in every language, never over the title nor over the list", function()
    sim.startRun(true)
    applySeed({ items = { ["Kestrel Key"] = { k = "layout", c = "p" } } })
    _G.apReceivedHistory = {}
    apReceiveItem("Kestrel Key", "Axel")
    for _, lang in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(lang, "test")
        openDashboard("journal")
        local title = apUi.upper(apT("dash.journal.items"))
        local titleDraw, legend, first = nil, nil, nil
        for _, draw in ipairs(sim.draws) do
            if draw.text == title and titleDraw == nil then titleDraw = draw end
            if draw.text == apT("dash.class.p") and legend == nil then legend = draw end
            local row = draw.text == "Kestrel Key" or draw.text == apUi.upper(apT("dash.journal.live"))
            if row and (first == nil or draw.y < first.y) then first = draw end
        end
        check(titleDraw ~= nil, lang .. ": the title is drawn")
        check(legend ~= nil, lang .. ": the legend is drawn")
        if titleDraw and legend then
            local titleEnd = titleDraw.x + apUi.width(titleDraw.size, titleDraw.text)
            check(legend.x > titleEnd + 8 or legend.y > titleDraw.y + 12,
                lang .. ": past the title on its line, or on a line of its own under it")
        end
        check(first ~= nil and legend ~= nil and first.y >= legend.y + 14, lang .. ": the list starts under it")
        closeDashboard()
    end
    apLangSet("en", "test")
end)

test("journal: an item's class survives a restart, and a journal saved before classes still loads", function()
    sim.startRun(true)
    sim.durable = {}
    applySeed({ seed_hash = "journal-class", items = { ["Breach Trap"] = { k = "trap", eff = "breach", c = "t" } } })
    _G.apReceivedHistory = {}
    apReceiveItem("Breach Trap", "Axel")
    local key = "ap_journal_" .. tostring(apSeedFingerprint())
    sim.durable[key] = sim.durable[key] .. "\30Glaive Beam\31Axel"

    _G.apReceivedHistory = {}
    apContractResetForTesting()
    applySeed({ seed_hash = "journal-class", items = { ["Breach Trap"] = { k = "trap", eff = "breach", c = "t" } } })
    openDashboard("journal")
    check(sameColor(drawnColor("Breach Trap"), "bad"), "the trap is still red after the restart")
    check(drawnColor("Glaive Beam") ~= nil, "an entry from an older journal is still listed")
    equals(_G.apReceivedHistory[2].sender, "Axel", "with its sender")
    closeDashboard()
end)

test("dashboard: a system already on the ship counts its upgrades, its blueprint missing", function()
    applySeed({ caps = { shields = 7 } })
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    apToggleHud()
    apDashboardPage(3)
    sim.renderGui()
    apToggleHud()
    check(sim.drawnText(apT("dash.system.aboard", { received = 0, total = 7 })),
        "shields on the ship read 0/7, blueprint missing, like the other systems")
    apToggleHud()
    apDashboardPage(3)
    equals(sim.systemStatus("teleporter"), apT("dash.system.locked"), "and a system the ship lacks still reads as locked")
    apToggleHud()
end)

test("dashboard: with no known count of upgrades, a system on the ship reads on board, never a question mark", function()
    applySeed({ caps = {} })
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    apToggleHud()
    apDashboardPage(3)
    sim.renderGui()
    apToggleHud()
    check(sim.drawnText(apT("dash.system.on_board")), "shields on the ship read on board")
    check(not sim.drawnText("?"), "no question mark anywhere on the systems page")
end)

test("dashboard: the systems page lays them out as the game's bar, and a click tells one in its window", function()
    applySeed({ caps = { shields = 4, doors = 3 } })
    _G.apInventory = { ships = {}, systemCaps = { shields = 3 }, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    apToggleHud()
    apDashboardPage(3)
    sim.renderGui()
    check(sim.drawnText(apT("dash.systems.group.main")), "the systems on their tab")
    check(sim.drawnText(apT("dash.systems.group.sub")), "the subsystems on theirs")
    local doors = nil
    for index = 1, 16 do
        local area = apDashboardAreaForTesting("system:" .. index)
        if area and index == 15 then doors = area end
    end
    check(doors ~= nil, "each system can be clicked")
    sim.click(doors.x + 4, doors.y + 4)
    sim.renderGui()
    check(sim.drawnText(apUi.upper(apSystemLabel("doors"))), "the click tells the door system in the window beside")
    apToggleHud()
end)

test("dashboard: upgrades received before the blueprint are counted, not shown as locked", function()
    applySeed({ caps = { cloaking = 3 } })
    _G.apInventory = { ships = {}, systemCaps = { cloaking = 3 }, blueprints = {}, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    check(not apSystemUnlocked("cloaking"), "no cloaking blueprint in this test")
    apToggleHud()
    apDashboardPage(3)
    equals(sim.systemStatus("cloaking"), apT("dash.system.aboard", { received = 2, total = 3 }),
        "cloaking reads 2/3, blueprint missing, not locked")
    apToggleHud()
end)

test("dashboard: the ships page only lists the seed's layouts", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 1 },
        layouts = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_ROCK", "PLAYER_SHIP_ROCK_3" },
        loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship" },
    })
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.header", { done = 1, total = 3 })), "three layouts in the seed")
    check(not sim.drawnText(apShipLabel("PLAYER_SHIP_MANTIS")), "a ship left out is not listed")
    check(sim.drawnText(apT("dash.ships.type", { letter = "C" })), "the Rock C is")
    local said = false
    for _, draw in ipairs(sim.draws) do
        local value = tostring(draw.text or "")
        if #value >= 3 and apT("hangar.out_of_seed"):find(value, 1, true) == 1 then said = true end
    end
    check(said and sim.drawnText("B"), "the Rock B left out says so over its picture, it does not just vanish")
    closeDashboard()
end)

test("dashboard: Multiverse ships come from the seed, not from the base game's list", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 1 },
        multiverse = true,
        layouts = { "PLAYER_SHIP_MVKESTREL", "PLAYER_SHIP_UNION", "PLAYER_SHIP_UNION_2" },
        loc = { ["PLAYER_SHIP_UNION_2:victory"] = "Union Cruiser B: Defeat the Flagship" },
    })
    _G.apInventory.ships = { "PLAYER_SHIP_MVKESTREL" }
    -- Multiverse's ships are not in the base game's ftl.dat, the fake only knows them here.
    sim.shipNames.PLAYER_SHIP_UNION, sim.shipClasses.PLAYER_SHIP_UNION = "Chrysippus", "Union Cruiser"
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.header", { done = 1, total = 3 })), "three Multiverse layouts")
    check(sim.drawnText(apShipLabel("PLAYER_SHIP_UNION")), "the Union Cruiser has its row")
    check(sim.drawnText("Union Cruiser"), "under its class, as the seed names it")
    check(not sim.drawnText("Chrysippus"), "not under the name of the ship itself")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 1 })), "with its check left")
    closeDashboard()
end)

test("dashboard: a Multiverse ship shows the race of most of its crew, a base game seed does not", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 1 },
        multiverse = true,
        layouts = { "PLAYER_SHIP_ZOLTAN", "PLAYER_SHIP_UNION" },
    })
    sim.shipNames.PLAYER_SHIP_ZOLTAN, sim.shipClasses.PLAYER_SHIP_ZOLTAN = "Paragon", "Ministry Cruiser"
    sim.shipNames.PLAYER_SHIP_UNION, sim.shipClasses.PLAYER_SHIP_UNION = "Chrysippus", "Union Cruiser"
    sim.shipCrews = { PLAYER_SHIP_ZOLTAN = { "human", "zoltan", "zoltan" }, PLAYER_SHIP_UNION = {} }
    sim.crewTitles = { zoltan = "Zoltan", human = "Human" }
    openDashboard("ships")
    check(sim.drawnText("Zoltan"), "the Ministry Cruiser is flown by Zoltans")
    check(not sim.drawnText("Human"), "the race of most of the crew, not the first one")
    closeDashboard()
    equals(apShipSpecies("PLAYER_SHIP_UNION"), nil, "a ship without a crew list shows no race")
    sim.shipNames.PLAYER_SHIP_MILITIA = "Militia"
    sim.shipCrews.PLAYER_SHIP_MILITIA = { "human", "LIST_CREW_MILITIA_RANDOM", "LIST_CREW_MILITIA_RANDOM" }
    sim.crewTitles.LIST_CREW_MILITIA_RANDOM = "Rock"
    equals(apShipSpecies("PLAYER_SHIP_MILITIA"), nil, "a crew drawn from a random list shows no race")

    applySeed({ goal = { kind = "victories", count = 1 }, layouts = { "PLAYER_SHIP_HARD" } })
    sim.shipCrews = { PLAYER_SHIP_HARD = { "human" } }
    equals(apShipSpecies("PLAYER_SHIP_HARD"), nil, "base game names already say the race")
    sim.shipCrews, sim.crewTitles = nil, nil
end)

test("dashboard: under Multiverse, A victory counts goes after the race, not over it", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 2 },
        multiverse = true,
        layouts = { "PLAYER_SHIP_ZOLTAN" },
    })
    _G.apInventory.ships = { "PLAYER_SHIP_ZOLTAN" }
    sim.shipNames.PLAYER_SHIP_ZOLTAN, sim.shipClasses.PLAYER_SHIP_ZOLTAN = "Paragon", "Ministry Cruiser"
    sim.shipCrews = { PLAYER_SHIP_ZOLTAN = { "zoltan", "zoltan" } }
    sim.crewTitles = { zoltan = "Zoltan" }
    openDashboard("ships")
    local race, victory
    for _, draw in ipairs(sim.draws) do
        if draw.text == "Zoltan" then race = draw end
        if draw.text == apT("dash.ships.victory_counts") then victory = draw end
    end
    closeDashboard()
    sim.shipCrews, sim.crewTitles = nil, nil
    check(race ~= nil and victory ~= nil, "both the race and the victory line are drawn")
    if race and victory then
        check(victory.y ~= race.y or victory.x >= race.x + Graphics.freetype.easy_measureWidth(9, race.text),
            "the victory line does not cover the race")
    end
end)

test("dashboard: a seed with many ships scrolls the ships page instead of drawing names over each other", function()
    sim.startRun(true)
    dashboardSeed()
    local gameShips, seedShips, inSeed = _G.apGameData.ships, _G.apSeedShips, _G.apLayoutInSeed
    local many = {}
    for index = 1, 28 do many[index] = { name = "PLAYER_SHIP_HARD", layouts = 1 } end
    _G.apGameData.ships = many
    if seedShips then _G.apSeedShips = function() return many end end
    _G.apLayoutInSeed = function() return true end
    openDashboard("ships")
    local names, counts = {}, {}
    for _, draw in ipairs(sim.draws) do
        if draw.text == apUi.upper(apShipLabel("PLAYER_SHIP_HARD")) then names[#names + 1] = draw end
        local value = tostring(draw.text)
        if value == apT("dash.ships.clear") or value:find(apT("dash.ships.remaining", { n = 0 }):gsub("0", ""), 1, true) then
            counts[#counts + 1] = draw
        end
    end
    _G.apGameData.ships, _G.apSeedShips, _G.apLayoutInSeed = gameShips, seedShips, inSeed
    check(#names > 0 and #names < 28, "only the cards that fit are drawn")
    local apart = #counts > 0
    for _, name in ipairs(names) do
        for _, count in ipairs(counts) do
            if count.x == name.x and math.abs(count.y - name.y) < 16 then apart = false end
        end
    end
    check(apart, "a ship's name and its checks left keep their own lines")
    closeDashboard()
end)

test("dashboard: the systems page counts the upgrades of the ship being flown", function()
    sim.startRun(true)
    dashboardSeed()
    _G.apInventory.systemCaps = { shields = 1 }
    _G.apInventory.blueprints = { shields = true }
    _G.apInventory.shipCaps = { PLAYER_SHIP_HARD = { shields = 2 }, PLAYER_SHIP_ROCK = { shields = 5 } }
    openDashboard("systems")
    check(sim.drawnText(apT("hud.system.received", { n = 2 })), "the Kestrel's two upgrades, not the Rock's")
    closeDashboard()
    _G.apInventory.shipCaps = {}
end)

test("profile: a Multiverse ship already unlocked counts, the MV Kestrel does not", function()
    sim.unlocked = {}
    sim.unlocked["PLAYER_SHIP_MVKESTREL"] = true
    check(not apProfileHasShips({ "PLAYER_SHIP_MVKESTREL", "PLAYER_SHIP_UNION_2" }), "a fresh Multiverse profile")
    sim.unlocked["PLAYER_SHIP_UNION_2"] = true
    check(apProfileHasShips({ "PLAYER_SHIP_MVKESTREL", "PLAYER_SHIP_UNION_2" }), "the Union B was unlocked before")
    sim.unlocked = {}
end)

test("dashboard: checks of a ship whose name has an underscore are counted on its row", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 1 },
        layouts = { "PLAYER_SHIP_AUTO", "PLAYER_SHIP_AUTO_FED" },
        loc = { ["PLAYER_SHIP_AUTO_FED:victory"] = "Federation Auto-Cruiser A: Defeat the Flagship",
                ["PLAYER_SHIP_AUTO:victory"] = "Auto-Cruiser A: Defeat the Flagship" },
    })
    _G.apInventory.ships = {}
    openDashboard("ships")
    local remaining = apT("dash.ships.remaining", { n = 1 })
    local found = 0
    for _, draw in ipairs(sim.draws) do
        if draw.text == remaining then found = found + 1 end
    end
    equals(found, 2, "one check left on each row, not two on the Auto-Cruiser's")
    closeDashboard()
end)

test("dashboard: the This run card only promises what the seed's settings let an option do", function()
    local function seed(options, extra)
        local data = { goal = { kind = "victories", count = 3 }, items = {}, loc = { ["shop:1"] = "Archipelago Shop 1" },
                       options = options }
        for key, value in pairs(extra or {}) do data[key] = value end
        applySeed(data)
    end
    sim.startRun(true)

    seed({ free_upgrades = 1, system_install = 1 })
    openDashboard("overview")
    check(sim.drawnText(apT("dash.run.free_upgrades")), "free upgrades with capped systems: said")
    check(sim.drawnText(apT("dash.run.install.start")), "systems put aboard with blueprints in the seed: said")
    closeDashboard()

    seed({ free_upgrades = 1, system_install = 2 }, { system_caps = false, system_blueprints = false })
    openDashboard("overview")
    check(not sim.drawnText(apT("dash.run.free_upgrades")), "no progressive upgrades: nothing to give for free")
    check(not sim.drawnText(apT("dash.run.install.now")), "no blueprints: nothing to put aboard")
    closeDashboard()

    seed({})
    openDashboard("overview")
    check(not sim.drawnText(apT("dash.run.free_upgrades")), "and nothing without the options")
    closeDashboard()
end)

test("in logic: a check is in logic once its layout's items and its blueprints are received", function()
    apContractResetForTesting()
    applySeed({ loc = { ["PLAYER_SHIP_ROCK:sector:3"] = "Rock Cruiser A: Reach sector 3" },
                items = { ["Rock Cruiser Key"] = { k = "ship", bp = "PLAYER_SHIP_ROCK" },
                          ["Shields blueprint"] = { k = "cap", sys = "shields" } },
                logic = { layouts = { PLAYER_SHIP_ROCK = { "Rock Cruiser Key" } },
                          checks = { ["PLAYER_SHIP_ROCK:sector:3"] = { ways = { { l = "PLAYER_SHIP_ROCK", i = {} } },
                                                                        bp = 1, pass = 0 } },
                          blueprint_items = { "Shields blueprint" } } })
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:3"), false, "nothing received yet")
    apReceiveItem("Rock Cruiser Key", "Nina", false, 0)
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:3"), false, "the ship, not the blueprint")
    apReceiveItem("Shields blueprint", "Nina", false, 1)
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:3"), true, "both: in logic")
    apContractResetForTesting()
    applySeed({})
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:3"), nil, "a seed without the logic copy says nothing")
end)

test("progressive unlocks the system: the first Progressive item unlocks its system and is its blueprint in logic", function()
    apContractResetForTesting()
    _G.apInventory.blueprints = {}
    applySeed({ kinds = { "ship", "cap", "cap_unlock" }, kinds_required = { "cap_unlock" },
                loc = { ["PLAYER_SHIP_ROCK:sector:3"] = "Rock Cruiser A: Reach sector 3" },
                items = { ["Rock Cruiser Key"] = { k = "ship", bp = "PLAYER_SHIP_ROCK" },
                          ["Progressive Shields"] = { k = "cap", sys = "shields", ub = true } },
                logic = { layouts = { PLAYER_SHIP_ROCK = { "Rock Cruiser Key" } },
                          checks = { ["PLAYER_SHIP_ROCK:sector:3"] = { ways = { { l = "PLAYER_SHIP_ROCK",
                                                                                  i = { "Shields blueprint" } } },
                                                                        bp = 1, pass = 0 } },
                          blueprint_items = { "Shields blueprint" },
                          unlocks = { ["Progressive Shields"] = "Shields blueprint" } } })
    check(not sim.logged("SEED REFUSED"), "the mod knows the seed's kind")
    apReceiveItem("Rock Cruiser Key", "Nina", false, 0)
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:3"), false, "no shields yet")
    apReceiveItem("Progressive Shields", "Nina", false, 1)
    sim.tick(240)
    equals(_G.apInventory.blueprints.shields, true, "the shields are unlocked")
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:3"), true, "and count as the blueprint: in logic")
end)

test("in logic: a shared shop slot past sector 4 needs one layout holding both its key and its pass", function()
    apContractResetForTesting()
    applySeed({ loc = { ["shop:6:1"] = "AP Store: Sector 6, slot 1" },
                logic = { layouts = { PLAYER_SHIP_ROCK = { "Rock Cruiser Key" }, PLAYER_SHIP_STEALTH = { "Stealth Cruiser Key" } },
                          passes = { PLAYER_SHIP_ROCK = "Sector Pass (Rock)", PLAYER_SHIP_STEALTH = "Sector Pass (Stealth)" },
                          checks = { ["shop:6:1"] = { ways = { { l = "PLAYER_SHIP_ROCK", i = {} },
                                                               { l = "PLAYER_SHIP_STEALTH", i = {} } }, bp = 0, pass = 1 } },
                          blueprint_items = {} } })
    apReceiveItem("Rock Cruiser Key", "Nina", false, 0)
    apReceiveItem("Sector Pass (Stealth)", "Nina", false, 1)
    equals(apInLogic("shop:6:1"), false, "the Rock without its pass, a pass for a Stealth not received: not in logic")
    apReceiveItem("Sector Pass (Rock)", "Nina", false, 2)
    equals(apInLogic("shop:6:1"), true, "the Rock with its own pass: in logic")
    apContractResetForTesting()
    applySeed({})
end)

test("in logic: with shop_per_ship, a deep shop slot only counts its owner's pass, even from an older seed", function()
    apContractResetForTesting()
    local saved = _G.apShopConfig.owners
    _G.apShopConfig.owners, _G.apShopConfig.sectors, _G.apShopConfig.per = { "PLAYER_SHIP_ROCK", "PLAYER_SHIP_STEALTH" }, 8, nil
    applySeed({ loc = { ["shop:14"] = "AP Store: slot 14" },
                logic = { layouts = { PLAYER_SHIP_ROCK = { "Rock Cruiser Key" }, PLAYER_SHIP_STEALTH = { "Stealth Cruiser Key" } },
                          passes = { PLAYER_SHIP_ROCK = "Sector Pass (Rock)", PLAYER_SHIP_STEALTH = "Sector Pass (Stealth)" },
                          checks = { ["shop:14"] = { ways = { { l = "PLAYER_SHIP_ROCK", i = {} },
                                                              { l = "PLAYER_SHIP_STEALTH", i = {} } }, bp = 0, pass = 1 } },
                          blueprint_items = {} } })
    apReceiveItem("Rock Cruiser Key", "Nina", false, 0)
    apReceiveItem("Stealth Cruiser Key", "Nina", false, 1)
    apReceiveItem("Sector Pass (Rock)", "Nina", false, 2)
    equals(apInLogic("shop:14"), false, "slot 14 is sold aboard the Stealth: the Rock's pass does not open it")
    apReceiveItem("Sector Pass (Stealth)", "Nina", false, 3)
    equals(apInLogic("shop:14"), true, "the Stealth's own pass does")
    _G.apShopConfig.owners, _G.apShopConfig.sectors = saved, nil
    apContractResetForTesting()
    applySeed({})
end)

test("in logic: Sector Passes, the ship's own systems and unowned ships count like the apworld's logic", function()
    apContractResetForTesting()
    applySeed({ loc = { ["PLAYER_SHIP_ROCK:sector:5"] = "Rock Cruiser A: Reach sector 5",
                        ["sys:cloaking"] = "Install Cloaking", ["crew:engi"] = "First Engi aboard" },
                logic = { layouts = { PLAYER_SHIP_ROCK = { "Rock Cruiser Key" }, PLAYER_SHIP_STEALTH = { "Stealth Cruiser Key" } },
                          passes = { PLAYER_SHIP_ROCK = "Sector Pass (Rock)", PLAYER_SHIP_STEALTH = "Sector Pass (Stealth)" },
                          checks = {
                              ["PLAYER_SHIP_ROCK:sector:5"] = { ways = { { l = "PLAYER_SHIP_ROCK", i = {} } }, bp = 0, pass = 1 },
                              ["sys:cloaking"] = { ways = { { l = "PLAYER_SHIP_ROCK", i = { "Cloaking blueprint" } },
                                                            { l = "PLAYER_SHIP_STEALTH", i = {} } }, bp = 0, pass = 0 },
                              ["crew:engi"] = { ways = { { l = "PLAYER_SHIP_ROCK", i = {} } }, bp = 0, pass = 0 },
                          },
                          blueprint_items = {} } })
    equals(apInLogic("crew:engi"), false, "no ship received: nothing in logic")
    apReceiveItem("Rock Cruiser Key", "Nina", false, 0)
    equals(apInLogic("crew:engi"), true, "the Rock: the Engi check is in logic")
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:5"), false, "sector 5 needs the Rock's first Sector Pass")
    apReceiveItem("Sector Pass (Stealth)", "Nina", false, 1)
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:5"), false, "another ship's pass does not count")
    apReceiveItem("Sector Pass (Rock)", "Nina", false, 2)
    equals(apInLogic("PLAYER_SHIP_ROCK:sector:5"), true, "its own pass does")
    equals(apInLogic("sys:cloaking"), false, "Cloaking on the Rock needs its blueprint")
    apReceiveItem("Stealth Cruiser Key", "Nina", false, 3)
    equals(apInLogic("sys:cloaking"), true, "the Stealth starts with it")
    apContractResetForTesting()
    applySeed({})
end)

test("dashboard: the EnergyLink chip shows the shared pool in fuel, and a look at it is no empty answer", function()
    sim.startRun(true)
    dashboardSeed()
    apEnergyLinkConfigure({ enabled = true })
    _G.apEnergyLinkState.poolKnown = false
    local summary = apSeedSummary
    local restore = stub("apSeedSummary", function()
        local s = summary()
        s.links.energy = true
        return s
    end)
    openDashboard("overview")
    check(sim.drawnText(apT("dash.links.energy", { n = "?" })), "unknown until the server tells")
    closeDashboard()
    sim.clearLog()
    sim.netEvent("energy", { index = 0, value = 3500000 })
    sim.tick(2)
    openDashboard("overview")
    check(sim.drawnText(apT("dash.links.energy", { n = "3" })), "3.5 fuel worth of joules: 3 fuel")
    local said = false
    for _, line in ipairs(sim.screen) do
        if line:find(apT("energylink.empty"), 1, true) then said = true end
    end
    check(not said, "a look at the pool does not say it is empty")
    closeDashboard()

    -- The three links in French, with the pool's long label: TrapLink still gets its chip (Windows, 11/11).
    local trapRestore = stub("apSeedSummary", function()
        local s = summary()
        s.links.energy, s.links.death, s.links.trap = true, true, true
        return s
    end)
    apLangResolve("fr")
    -- A pool long enough that its label cannot share the card with the two other chips.
    local poolRestore = stub("apEnergyLinkPoolFuel", function() return 123456789012345678 end)
    openDashboard("overview")
    poolRestore()
    check(sim.drawnText("TrapLink"), "TrapLink is not pushed out by the pool's label")
    check(sim.drawnText(apT("dash.links.energy_short", { n = "123456789012345678" })),
        "the pool keeps its figure in the short label (Windows, 11/11)")
    check(sim.drawnText("DeathLink"), "nor DeathLink")
    closeDashboard()
    apLangResolve(nil)
    trapRestore()
    restore()
    apEnergyLinkConfigure({ enabled = false })
end)

test("EnergyLink: fuel the other players put in the shared reserve is announced, our own is not", function()
    sim.startRun(true)
    apEnergyLinkConfigure({ enabled = true })
    _G.apEnergyLinkState.poolKnown = false
    apEnergyLinkSync(2000000)
    sim.clearLog()
    apEnergyLinkSync(7500000)
    local said = false
    for _, line in ipairs(sim.screen) do
        if line:find(apT("energylink.others", { n = 5 }), 1, true) then said = true end
    end
    check(said, "5 fuel came from the others: the player reads it")
    sim.clearLog()
    _G.apEnergyLinkState.pool = _G.apEnergyLinkState.pool + 3000000
    apEnergyLinkSync(10500000)
    local quiet = true
    for _, line in ipairs(sim.screen) do
        if line:find(apT("energylink.others", { n = 3 }), 1, true) then quiet = false end
    end
    check(quiet, "our own deposit, already counted, is not taken for the others'")
    apEnergyLinkConfigure({ enabled = false })
end)

local function hangarWithSeed()
    sim.started = true
    sim.menuOpen = nil
    sim.hangarOpen = true
    dashboardSeed()
end

local function leaveHangar()
    if apDashboardOpen() then apToggleHud() end
    sim.hangarOpen = false
end

test("dashboard: TAB in the hangar opens it on the ships page, without pausing, and TAB or Esc closes it", function()
    hangarWithSeed()
    local gui = Hyperspace.App.gui
    gui.bPaused = false
    sim.keyDown(Defines.SDL.KEY_TAB)
    check(apDashboardOpen(), "TAB opens it in the hangar")
    sim.renderMenu()
    check(sim.drawnText(apT("dash.ships.header", { done = 0, total = 28 }):sub(1, 10)), "on the ships page")
    check(sim.drawnText(apUi.upper(apT("dash.close"))), "with its CLOSE button")
    equals(gui.bPaused, false, "there is no game to pause")
    sim.keyDown(Defines.SDL.KEY_TAB)
    check(not apDashboardOpen(), "TAB closes it")
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.keyDown(Defines.SDL.KEY_ESCAPE)
    check(not apDashboardOpen(), "Esc closes it")
    equals(gui.bPaused, false, "and nothing was left paused")
    leaveHangar()
end)

test("dashboard: TAB does nothing on the title screen or in the hangar without a seed", function()
    sim.started = true
    sim.menuOpen = nil
    sim.hangarOpen = false
    dashboardSeed()
    sim.keyDown(Defines.SDL.KEY_TAB)
    check(not apDashboardOpen(), "the title screen keeps TAB for the connection form")
    apContractResetForTesting()
    sim.hangarOpen = true
    sim.keyDown(Defines.SDL.KEY_TAB)
    check(not apDashboardOpen(), "no seed, no dashboard in the hangar")
    leaveHangar()
end)

test("dashboard: what depends on the run says to start one in the hangar", function()
    hangarWithSeed()
    sim.keyDown(Defines.SDL.KEY_TAB)
    for _, page in ipairs({ "overview", "systems" }) do
        apDashboardPage(page)
            sim.renderMenu()
        check(apDashboardOpen(), page .. " draws without a run")
        check(sim.drawnText(apT("dash.need_run")), page .. " says to start a run")
    end
    leaveHangar()
end)

test("dashboard: starting a run with it open closes it and the run plays", function()
    hangarWithSeed()
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.hangarOpen = false
    sim.startRun(true)
    check(not apDashboardOpen(), "the run starts with the dashboard closed")
    local gui = Hyperspace.App.gui
    gui.bPaused = false
    sim.keyDown(Defines.SDL.KEY_TAB)
    equals(gui.bPaused, true, "in the run TAB pauses again")
    sim.keyDown(Defines.SDL.KEY_TAB)
    equals(gui.bPaused, false, "and resumes")
end)

test("dashboard: the title screen closes a dashboard left open in the hangar", function()
    hangarWithSeed()
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.hangarOpen = false
    sim.renderMenu()
    check(not apDashboardOpen(), "closed once the hangar is gone")
end)

local function shipsDrawn()
    local names = {}
    sim.renderMenu()
    for _, draw in ipairs(sim.draws) do
        names[#names + 1] = tostring(draw.text)
    end
    return names
end

local function positionOf(names, wanted)
    for index, name in ipairs(names) do
        -- Card names are written in capitals, on the game's tabs.
        if name == wanted or name == apUi.upper(wanted) then return index end
    end
    return nil
end

test("dashboard: ships go by checks left, none left at the very end, and U or the button hides the locked ones", function()
    hangarWithSeed()
    apDashboardResetFilterForTesting()
    local label = function(name) return apShipLabel(name) end
    _G.apInventory.ships = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_FED", "PLAYER_SHIP_STEALTH" }
    local contract = _G.apContractState
    contract.locNames = {
        ["PLAYER_SHIP_FED:sector:2"] = "a",
        ["PLAYER_SHIP_HARD:sector:2"] = "b", ["PLAYER_SHIP_HARD:sector:3"] = "c",
        ["PLAYER_SHIP_ROCK:sector:2"] = "d", ["PLAYER_SHIP_ROCK:sector:3"] = "e", ["PLAYER_SHIP_ROCK:sector:4"] = "f",
    }
    sim.keyDown(Defines.SDL.KEY_TAB)
    local names = shipsDrawn()
    check(positionOf(names, label("PLAYER_SHIP_HARD")) < positionOf(names, label("PLAYER_SHIP_FED")),
        "the most checks left comes first")
    check(positionOf(names, label("PLAYER_SHIP_FED")) < positionOf(names, label("PLAYER_SHIP_STEALTH")),
        "a ship with nothing left goes last")
    check(positionOf(names, label("PLAYER_SHIP_ROCK")) == nil, "from the hangar, ships not unlocked are hidden")

    sim.keyDown(Defines.SDL.KEY_u)
    names = shipsDrawn()
    check(positionOf(names, label("PLAYER_SHIP_ROCK")) ~= nil, "U shows them again")
    check(positionOf(names, label("PLAYER_SHIP_FED")) < positionOf(names, label("PLAYER_SHIP_ROCK")),
        "after what can be flown, even with more checks left")
    check(positionOf(names, label("PLAYER_SHIP_ROCK")) < positionOf(names, label("PLAYER_SHIP_STEALTH")),
        "but before what has nothing left")

    local filter = apDashboardAreaForTesting("filter:1")
    sim.click(filter.x + 4, filter.y + 4)
    names = shipsDrawn()
    check(positionOf(names, label("PLAYER_SHIP_ROCK")) == nil, "the button hides them")
    _G.apInventory.ships = {}
    apDashboardResetFilterForTesting()
    leaveHangar()
end)

test("dashboard: checks left count every layout of a class, and a class with an underscore in its name", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 1 },
        layouts = { "PLAYER_SHIP_HARD" },
        loc = { ["PLAYER_SHIP_HARD:victory"] = "a", ["PLAYER_SHIP_HARD_2:victory"] = "b",
                ["PLAYER_SHIP_HARD_3:sector:2"] = "c" },
    })
    openDashboard("ships")
    check(sim.drawnText(apT("dash.ships.remaining", { n = 3 })), "A, B and C count for the class")
    closeDashboard()
    local saved = _G.apGameData.ships
    _G.apGameData.ships = { { name = "PLAYER_SHIP_AUTO_FED", layouts = 1 } }
    applySeed({
        goal = { kind = "victories", count = 1 },
        loc = { ["PLAYER_SHIP_AUTO_FED:victory"] = "a", ["PLAYER_SHIP_AUTO_FED_2:victory"] = "b" },
    })
    openDashboard("ships")
    _G.apGameData.ships = saved
    check(sim.drawnText(apT("dash.ships.remaining", { n = 2 })), "the whole name counts")
    closeDashboard()
end)

test("dashboard: from a run the ships page keeps every ship, until the filter is asked for, and it stays", function()
    apDashboardResetFilterForTesting()
    sim.startRun(true)
    dashboardSeed()
    openDashboard("ships")
    check(sim.drawnText(apShipLabel("PLAYER_SHIP_ROCK")), "a run lists the ships not unlocked")
    sim.keyDown(Defines.SDL.KEY_u)
    closeDashboard()
    openDashboard("ships")
    check(not sim.drawnText(apShipLabel("PLAYER_SHIP_ROCK")), "the choice holds when it opens again")
    closeDashboard()
    apDashboardResetFilterForTesting()
end)

test("dashboard: the run card counts the crew waiting for a free seat", function()
    sim.startRun(true)
    dashboardSeed()
    local restore = _G.apOwedCrewCount
    _G.apOwedCrewCount = function() return 2 end
    openDashboard("overview")
    _G.apOwedCrewCount = restore
    check(sim.drawnText(apT("dash.run.crew_waiting", { n = 2 })), "the wait stays visible after the message")
    closeDashboard()
end)

local function connectForChat()
    apContractResetForTesting()
    apNetResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ seed_hash = "CHAT" }) })
    sim.net.connected = true
    sim.tick(1)
    sim.net.said = {}
    apChatClearForTesting()
end

test("chat: what is typed on the Chat page goes to the server on Enter", function()
    connectForChat()
    sim.startRun(true)
    openDashboard("chat")
    sim.type("!hint Burst Laser")
    sim.keyDown(Defines.SDL.KEY_RETURN)
    equals(sim.net.said and sim.net.said[1], "!hint Burst Laser", "the text typed is sent as it is")
    equals(sim.fireForTesting("ON_KEY_DOWN", string.byte("w")), Defines.Chain.PREEMPT,
        "a letter typed there never reaches the game (W would fire a weapon)")
    equals(apDashboardPage("chat") and apDashboardOpen(), true, "the window stays open on its page")
    closeDashboard()
end)

test("chat: the text comes from the keyboard layout, not from the key codes (AZERTY)", function()
    connectForChat()
    sim.startRun(true)
    openDashboard("chat")
    equals(sim.net.capture, true, "the Chat page asks the module for the typed text")
    sim.layoutText = false
    -- On AZERTY the key that types "1" with Shift has the code of "&", and "é" has none of its own.
    sim.keyDown(304)
    sim.keyDown(string.byte("&"))
    sim.keyUp(304)
    sim.net.typed = sim.net.typed .. "1"
    sim.keyDown(50)
    sim.net.typed = sim.net.typed .. "\195\169"
    sim.renderGui()
    sim.keyDown(Defines.SDL.KEY_BACKSPACE)
    sim.layoutText = nil
    sim.type("e!")
    sim.keyDown(Defines.SDL.KEY_RETURN)
    equals(sim.net.said and sim.net.said[1], "1e!", "what FTL read is typed, and Backspace takes a whole letter")
    apDashboardPage("overview")
    sim.renderGui()
    equals(sim.net.capture, false, "another page lets the game have its text again")
    closeDashboard()
end)

test("dashboard: the top row turns the pages on an AZERTY keyboard too", function()
    sim.startRun(true)
    openDashboard("overview")
    sim.keyDown(string.byte("("))
    equals(apDashboardPageForTesting(), "journal", "the ( key, where 5 is, opens page 5")
    sim.keyDown(233)
    equals(apDashboardPageForTesting(), "ships", "and the key of 2 types an e with an accent")
    closeDashboard()
end)

test("chat: with an older module, the keys are read as on a US keyboard", function()
    connectForChat()
    local capture, take = sim.net.client.CaptureText, sim.net.client.TakeText
    sim.net.client.CaptureText, sim.net.client.TakeText = nil, nil
    sim.startRun(true)
    openDashboard("chat")
    sim.keyDown(304)
    sim.keyDown(string.byte("1"))
    sim.keyUp(304)
    sim.type("hint Burst Laser")
    sim.keyDown(Defines.SDL.KEY_RETURN)
    sim.net.client.CaptureText, sim.net.client.TakeText = capture, take
    equals(sim.net.said and sim.net.said[1], "!hint Burst Laser", "Shift+1 types the !, the rest follows")
    closeDashboard()
end)

test("chat: the server's lines are listed newest first, and the tab counts the unread ones", function()
    connectForChat()
    sim.startRun(true)
    sim.netEvent("chat", { name = "CommandResult", extra = "Hint: Burst Laser II is at\nKestrel B: Reach sector 5" })
    sim.netEvent("chat", { name = "Chat", extra = "Axel: gg" })
    sim.tick(1)
    equals(#apChatLines(), 3, "one entry per line")
    equals(apChatLines()[1].text, "Axel: gg", "newest first")
    equals(apChatLines()[2].text, "Hint: Burst Laser II is at", "a message of several lines reads top down")
    openDashboard("overview")
    check(sim.drawnText(apUi.upper(apT("dash.tab.chat", { n = "" }):gsub("^%s+", "")) .. " (3)"),
        "the Chat tab shows 3 unread lines")
    apDashboardPage("chat")
    sim.renderGui()
    check(sim.drawnText("Axel: gg"), "the Chat page lists the line")
    equals(apChatUnread(), 0, "and reading it clears the count")
    closeDashboard()
end)

test("chat: past 99 unread lines the tab shows 99+, and its name still fits its button", function()
    connectForChat()
    sim.startRun(true)
    for i = 1, 200 do sim.netEvent("chat", { name = "Chat", extra = "Axel: line " .. i }) end
    sim.tick(1)
    for _, lang in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(lang, "test")
        openDashboard("overview")
        local word = apUi.upper(apT("dash.tab.chat", { n = "" }):gsub("^%s+", "")) .. " (99+)"
        check(sim.drawnText(word), lang .. ": the Chat tab shows 99+")
        local area = apDashboardAreaForTesting("tab:6")
        check(area ~= nil and apUi.width(apUi.FONT_BUTTON, word) <= area.w, lang .. ": and its name fits its button")
        closeDashboard()
    end
    apLangSet("en", "test")
end)

test("chat: offline, nothing is sent and the page says why", function()
    connectForChat()
    sim.net.connected = false
    apNetResetForTesting()
    sim.startRun(true)
    openDashboard("chat")
    sim.type("hello")
    sim.keyDown(Defines.SDL.KEY_RETURN)
    equals(#sim.net.said, 0, "nothing said")
    equals(apChatLines()[1].text, apT("chat.offline"), "the page explains it")
    closeDashboard()
end)

test("Multiverse addon icon: lit while connected, dark when not", function()
    local icon = { name = "FTL_ARCHIPELAGO", image = "multiverse's own" }
    _G.mods = { multiverse = { icons = { { name = "OTHER" }, icon } } }
    local connected = true
    local restore = stub("apNetConnected", function() return connected end)
    equals(apMvAddonRefresh(), "on", "connected")
    equals(icon.image.primitive, "addons/ftl_archipelago_on.png", "the lit picture")
    connected = false
    equals(apMvAddonRefresh(), "off", "the link is lost")
    equals(icon.image.primitive, "addons/ftl_archipelago_off.png", "the dark picture")
    restore()
    _G.mods = nil
end)

local function imagesNamed(name)
    local found = {}
    for _, image in ipairs(sim.images) do
        if image.texture and image.texture.name == name then found[#found + 1] = image end
    end
    return found
end

test("dashboard button: one of the game's top bar buttons, yellow under the mouse, a click opens the dashboard", function()
    sim.startRun(true)
    local area = apHudButtonArea()
    sim.images = {}
    sim.renderGui()
    check(#imagesNamed("statusUI/top_optionswrench_on.png") > 0, "the box is cut from the game's wrench button")
    local icon = imagesNamed("ap_button_icon.png")[1]
    check(icon ~= nil and icon.x >= area.x and icon.x + icon.w <= area.x + area.w, "the logo sits inside the box")
    equals(#imagesNamed("ap_button.png"), 0, "not the old picture")
    Hyperspace.Mouse = { position = { x = area.x + 5, y = area.y + 5 } }
    sim.images = {}
    sim.renderGui()
    check(#imagesNamed("statusUI/top_optionswrench_select2.png") > 0, "the game's yellow box under the mouse")
    equals(#imagesNamed("statusUI/top_optionswrench_on.png"), 0, "and not the plain one")
    Hyperspace.Mouse = nil
    sim.click(area.x - 5, area.y + 5)
    check(not apDashboardOpen(), "a click beside it does nothing")
    sim.click(area.x + 5, area.y + 5)
    check(apDashboardOpen(), "a click on it opens the dashboard")
    apToggleHud()
end)

test("dashboard button: Trapper444's whole button when the game's box is redrawn at another size", function()
    sim.missingImages = { ["statusUI/top_optionswrench_on.png"] = true }
    apHudButtonResetForTesting()
    sim.startRun(true)
    sim.images = {}
    sim.renderGui()
    check(#imagesNamed("ap_button.png") > 0, "the old picture stands in")
    sim.missingImages = nil
    apHudButtonResetForTesting()
end)

test("dashboard button: hidden and dead under the game's windows (pause menu, event, map, ship screens, store), like FTL's own top buttons", function()
    sim.startRun(true)
    local area = apHudButtonArea()
    local function shown()
        sim.images = {}
        if sim.tabOpen then sim.renderTab(sim.tabOpen) end
        sim.renderGui()
        return #imagesNamed("ap_button_icon.png") > 0
    end
    check(shown(), "drawn in a plain run")
    local order = {}
    for name, open in pairs({
        ["pause menu"] = function(on) sim.pauseOpen = on end,
        event = function(on) sim.choiceBoxShown = on end,
        map = function(on) sim.starMap.bOpen = on end,
        ["ship screens"] = function(on) sim.tabOpen = on and "upgrade" or nil end,
        ["store"] = function(on) sim.tabOpen = on and "store" or nil end,
    }) do
        order[#order + 1] = name
        open(true)
        check(not shown(), "not drawn under the " .. name)
        sim.click(area.x + 5, area.y + 5)
        check(not apDashboardOpen(), "a click under the " .. name .. " does not open the dashboard")
        if apDashboardOpen() then apToggleHud() end
        open(false)
        shown()
    end
    check(shown(), "back once the windows are closed (" .. table.concat(order, ", ") .. ")")
end)

test("dashboard button: not drawn outside a run", function()
    sim.startRun(true)
    sim.menuOpen = true
    Hyperspace.App.menu.bOpen = true
    sim.images = {}
    sim.renderGui()
    for _, image in ipairs(sim.images) do
        check(not (image.texture and (image.texture.name == "ap_button.png"
            or image.texture.name == "ap_button_icon.png")), "no button on the menu")
    end
    Hyperspace.App.menu.bOpen = false
end)

test("dashboard: under Multiverse the race keeps its line, the Sector Pass counts stay under each picture", function()
    sim.startRun(true)
    dashboardSeed()
    applySeed({ options = { sector_locks = 1 }, loc = { ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2" } })
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    _G.apInventory.passes = { PLAYER_SHIP_HARD = 1 }
    local restore = stub("apShipSpecies", function() return "Slug Clansman" end)
    openDashboard("ships")
    check(sim.drawnText("Slug Clansman"), "the race is written")
    check(not sim.drawnText(apT("dash.ships.passes")), "the caption gives way, nothing drawn over the race")
    check(sim.drawnText(apT("dash.ships.type.passes_short", { letter = "A", n = 1 })), "the counts stay")
    closeDashboard()
    restore()
    _G.apInventory.passes = nil
    applySeed({})
end)

local function gamePictures()
    local seen = {}
    for _, image in ipairs(sim.images) do
        local name = tostring(image.texture.name)
        seen[name] = (seen[name] or 0) + 1
    end
    return seen
end

test("dashboard look: the honeycomb fills each window's well from its top, under the title too, on every page", function()
    sim.startRun(true)
    dashboardSeed()
    for _, page in ipairs({ "overview", "ships", "systems", "checks", "journal", "chat" }) do
        sim.images = {}
        openDashboard(page)
        local wells, hex = {}, {}
        for _, image in ipairs(sim.images) do
            local name = tostring(image.texture.name)
            if name == "optionsUI/escape_main.png" then wells[image.x .. "," .. image.y] = true end
            if name == "dash_hex.png" and image.alpha == 0.4 then hex[#hex + 1] = image end
        end
        local starts, stray = 0, nil
        for _, piece in ipairs(hex) do
            local first = true
            for _, other in ipairs(hex) do
                if (other.x + other.w == piece.x and other.y == piece.y)
                    or (other.y + other.h == piece.y and other.x == piece.x) then
                    first = false
                    break
                end
            end
            if first then
                starts = starts + 1
                if not wells[(piece.x - 6) .. "," .. (piece.y - 6)] then stray = piece.x .. "," .. piece.y end
            end
        end
        check(starts > 0, page .. ": the windows have their honeycomb")
        check(stray == nil, page .. ": each honeycomb starts at its well's top corner, no plain band under the title"
            .. (stray and (" (one starts at " .. stray .. ")") or ""))
    end
    closeDashboard()
end)

test("dashboard look: the game's own pictures and buttons, the way its Options window and pause menu are drawn", function()
    sim.startRun(true)
    dashboardSeed()
    sim.images = {}
    openDashboard("overview")
    local seen = gamePictures()
    -- Every window is the game's Options window (blue under Multiverse), each with its label and its well.
    check((seen["optionsUI_new.png"] or 0) >= 9 * 12, "the overview is a dozen of the game's windows")
    check((seen["dash_frame.png"] or 0) == 0, "Trapper's whole-screen frame is gone")
    check((seen["dash_hex.png"] or 0) > 0, "Trapper's honeycomb lies in the wells")
    check((seen["optionsUI/escape_main.png"] or 0) >= 7, "each page button sits in a slot of the pause menu, the page in a dark well")
    check((seen["optionsUI/defaults_base.png"] or 0) == 0, "CLOSE no longer hangs in a tab under the window")
    for name in pairs(seen) do
        check(not name:find("^archipelago/dash/"), "no picture of the mod's old look: " .. name)
    end
    check(sim.drawnText(apUi.upper(apT("dash.tab.ships", { n = "" }):gsub("^%s+", ""))), "the page buttons are named")
    check(sim.drawnText(apUi.upper(apT("dash.close"))), "and so is CLOSE")
    local tab = apDashboardAreaForTesting("tab:2")
    sim.click(tab.x + 4, tab.y + 4)
    equals(apDashboardPageForTesting(), "ships", "a page button turns to its page")
    sim.click(apDashboardAreaForTesting("close").x + 4, apDashboardAreaForTesting("close").y + 4)
    check(not apDashboardOpen(), "CLOSE closes it")
end)

test("dashboard look: a picture of another size, from a mod that redraws it, is not cut up", function()
    sim.startRun(true)
    dashboardSeed()
    local picture = apUi.image("optionsUI_new.png")
    picture.width = 1024
    sim.images = {}
    openDashboard("overview")
    check((gamePictures()["optionsUI_new.png"] or 0) == 0, "the window is drawn flat")
    check(sim.drawnText(apUi.upper(apT("dash.close"))), "and still has its CLOSE")
    closeDashboard()
    picture.width = 826
end)

test("dashboard look: Multiverse's colours under Multiverse, and only in the dashboard", function()
    local game = _G.apGameName
    sim.startRun(true)
    dashboardSeed()
    local setColor = Graphics.CSurface.GL_SetColor
    local used = {}
    Graphics.CSurface.GL_SetColor = function(color)
        used[string.format("%.2f %.2f %.2f", color.r, color.g, color.b)] = true
        return setColor(color)
    end
    local blue = apUi.color("border")
    _G.apGameName = "FTL Multiverse"
    openDashboard("overview")
    Graphics.CSurface.GL_SetColor = setColor
    closeDashboard()
    _G.apGameName = game
    check(used["0.78 0.87 1.00"], "the Multiverse build writes its titles in light blue")
    check(apUi.override == nil, "the colours are dropped once the window is drawn")
    equals(string.format("%.2f", apUi.color("border").b), string.format("%.2f", blue.b), "the other screens keep theirs")
end)

test("dashboard: in every language, each page button on the left holds its whole word", function()
    sim.startRun(true)
    dashboardSeed()
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        openDashboard("ships")
        local names = { "dash.tab.overview", "dash.tab.ships", "dash.tab.systems", "dash.tab.checks",
                        "dash.tab.journal", "dash.tab.chat" }
        for index, key in ipairs(names) do
            local area = apDashboardAreaForTesting("tab:" .. index)
            local word = apUi.upper((apT(key, { n = "" }):gsub("^%s+", "")))
            check(area ~= nil and apUi.width(apUi.FONT_BUTTON, word) <= area.w - 8,
                code .. ": " .. word .. " fits its button")
        end
        local close = apDashboardAreaForTesting("close")
        check(apUi.width(apUi.FONT_BUTTON, apUi.upper(apT("dash.close"))) <= close.w - 8, code .. ": and CLOSE too")
        for _, key in ipairs({ "dash.side.online", "dash.side.offline", "dash.side.noseed", "dash.side.solo" }) do
            check(apUi.width(12, apUi.upper(apT(key))) <= 150,
                code .. ": " .. apT(key) .. " fits its label under the buttons without the small font")
        end
    end
    apLangSet("en", "test")
    closeDashboard()
end)

test("dashboard: tabs and buttons write capitals the way FTL does, accented letters too", function()
    equals(apUi.upper("Übersicht"), "ÜBERSICHT", "German")
    equals(apUi.upper("Systèmes"), "SYSTÈMES", "French")
    equals(apUi.upper("Diário"), "DIÁRIO", "Portuguese")
    -- Windows under a cp1252 locale: string.upper turns byte 0x9C (oe) into 0x8C, the second byte of Ü becomes Ì.
    local upper = string.upper
    string.upper = function(value) return (upper(value):gsub("\156", "\140")) end
    local ok, result = pcall(apUi.upper, "Übersicht")
    string.upper = upper
    equals(result, "ÜBERSICHT", "a code page locale does not change the bytes of accented letters")
end)

test("dashboard: in a run, a system on the ship tells its level and how far it may go, a locked one what a store does", function()
    applySeed({ caps = { shields = 4, cloaking = 2 } })
    _G.apInventory = { ships = {}, systemCaps = { shields = 3 }, blueprints = { shields = true },
                       startingUpgrades = { shields = 1 }, shopAvailability = {} }
    sim.startRun(true)
    local saved = _G.apSystemRunInfo
    _G.apSystemRunInfo = function(name)
        if name == "shields" then return { level = 3, cap = 5, base = 1, start = 1, gameMax = 8 } end
        return nil
    end
    apToggleHud()
    apDashboardPage(3)
    sim.systemStatus("shields")
    local aboard = false
    pcall(function()
        local list = Hyperspace.ships.player.vSystemList
        for i = 0, list:size() - 1 do
            if Hyperspace.ShipSystem.SystemIdToName(list[i].iSystemType) == "shields" then aboard = true end
        end
    end)
    if aboard then
        check(sim.drawnText(apT("dash.system.run.level", { level = 3, cap = 5 })), "shields: level 3 on the ship, up to 5")
    end
    check(sim.drawnText(apT("dash.system.start", { n = 1 })), "and its free level at the start of each run")
    sim.systemStatus("cloaking")
    check(sim.drawnText(apT("dash.system.note.refund")), "cloaking has no blueprint: a store purchase is refunded")
    check(sim.drawnText(apT("dash.system.run.absent")), "and it is not on this ship")
    _G.apSystemRunInfo = saved
    apToggleHud()
end)

test("dashboard: a system lists by name the items it still waits for, to ask a hint for them", function()
    applySeed({ kinds = { "filler", "cap" }, caps = { shields = 4, cloaking = 2 }, items = {
        ["Progressive Shields"] = { k = "cap", sys = "shields" },
        ["Shields blueprint"] = { k = "cap", sys = "shields", n = 0 },
        ["Cloaking blueprint"] = { k = "cap", sys = "cloaking", n = 0 },
        ["Kestrel Cruiser: Progressive Shields"] = { k = "cap", sys = "shields", ship = "PLAYER_SHIP_HARD" },
    } })
    _G.apInventory = { ships = {}, systemCaps = { shields = 3 }, blueprints = { shields = true },
                       startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    apToggleHud()
    apDashboardPage(3)
    sim.systemStatus("shields")
    check(sim.drawnText(apT("dash.system.to_receive")), "the list has its title")
    check(sim.drawnText("Progressive Shields  x2"), "two Progressive Shields still to come (2 of 4 received)")
    check(not sim.drawnText("Shields blueprint"), "the blueprint is in: not listed")
    check(not sim.drawnText("Kestrel Cruiser: Progressive Shields"), "a ship's own copies are left out")
    sim.systemStatus("cloaking")
    check(sim.drawnText("Cloaking blueprint"), "a locked system waits for its blueprint")
    apToggleHud()
end)

-- An addon loaded before the mod (Onboard UI Rework) reads the clicks on the ship menu under the TAB.
local function addonLoadedBefore(id, fn)
    sim.handlers[id] = sim.handlers[id] or {}
    sim.handlerPriority = sim.handlerPriority or {}
    sim.handlerPriority[id] = sim.handlerPriority[id] or {}
    local list, priorities = sim.handlers[id], sim.handlerPriority[id]
    local at = #list + 1
    for index = 1, #list do
        if (priorities[index] or 0) <= 0 then
            at = index
            break
        end
    end
    table.insert(list, at, fn)
    table.insert(priorities, at, 0)
    return function()
        for index = #list, 1, -1 do
            if list[index] == fn then
                table.remove(list, index)
                table.remove(priorities, index)
            end
        end
    end
end

test("dashboard: a click on the TAB never reaches an addon's window under it", function()
    sim.startRun(true)
    dashboardSeed()
    local bought = 0
    local function buy()
        bought = bought + 1
        return Defines.Chain.PREEMPT
    end
    local removers = {
        addonLoadedBefore("ON_MOUSE_L_BUTTON_DOWN", function(x, y) return buy() end),
        addonLoadedBefore("ON_MOUSE_R_BUTTON_DOWN", function(x, y) return buy() end),
    }
    openDashboard(1)
    sim.fireForTesting("ON_MOUSE_L_BUTTON_DOWN", 600, 400)
    sim.fireForTesting("ON_MOUSE_R_BUTTON_DOWN", 600, 400)
    check(apDashboardOpen(), "the click on the window keeps the TAB open")
    equals(bought, 0, "neither click went through to the upgrade card under the TAB")
    closeDashboard()
    sim.fireForTesting("ON_MOUSE_R_BUTTON_DOWN", 190, 425)
    equals(bought, 1, "with the TAB closed, the addon gets its clicks again")
    for _, remove in ipairs(removers) do remove() end
end)

test("dashboard: a Multiverse achievement says what it asks, read from Multiverse's own list", function()
    equals(apAchievementDesc("ACH_ACC_25DEATHS"), "Die 25 times.", "the description Multiverse gives it")
    equals(apAchievementDesc("ACH_NOT_AN_ACHIEVEMENT"), nil, "nothing for an unknown one")
end)
