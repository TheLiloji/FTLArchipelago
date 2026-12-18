
local function catalog(weapons, crewList)
    apInventoryClear()
    for name, count in pairs(weapons or {}) do
        apInventory.shopAvailability[name] = count
    end
    for _, member in ipairs(crewList or {}) do
        apInventory.crew[#apInventory.crew + 1] = member
    end
end

local function menuShown()
    sim.renderGui()
    return sim.drawnText(apT("loadout.title"))
end

test("start-of-run menu: opens on a new run when something has been received", function()
    catalog({ LASER_BURST_3 = 2 })
    sim.startRun(true)
    check(menuShown(), "the Archipelago menu is on screen")
end)

test("start-of-run menu: not when resuming a saved game", function()
    catalog({ LASER_BURST_3 = 2 })
    sim.runVariables = {}
    sim.startRun(false)
    check(not menuShown(), "a resumed game keeps what it had already taken")
end)

test("start-of-run menu: back after quitting to the main menu before choosing", function()
    catalog({ LASER_BURST_3 = 2, BEAM_2 = 2 }, { { race = "energy" } })
    sim.startRun(true)
    menuShown()
    local before = sim.delivered()
    sim.click(apLoadoutPoint("row", "weapon", 1))
    sim.startRun(false)
    check(menuShown(), "the menu comes back on Continue")
    sim.click(apLoadoutPoint("row", "weapon", 2))
    equals(sim.delivered(), before + 1, "the weapon already taken still counts")
    local crew = sim.player.vCrewList:size()
    sim.click(apLoadoutPoint("row", "crew", 1))
    equals(sim.player.vCrewList:size(), crew + 1, "the crew member can still be taken")
end)

test("start-of-run menu: back even if the game was quit before it could show", function()
    catalog({ LASER_BURST_3 = 2 })
    sim.pauseOpen = true
    sim.startRun(true)
    check(not menuShown(), "hidden while the game is paused")
    sim.pauseOpen = false
    sim.startRun(false)
    check(menuShown(), "the menu shows on Continue")
end)

test("start-of-run menu: not reopened on a run from another seed", function()
    _G.apRunStartCheckForTesting = nil
    apContractResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      seed_hash = "loadout-first" })
    sim.startRun(true)
    apContractResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      seed_hash = "loadout-second" })
    catalog({ LASER_BURST_3 = 2 })
    sim.startRun(false)
    check(not menuShown(), "the run belongs to the first seed: no menu from the second")
    _G.apRunStartCheckForTesting = false
    check(menuShown(), "it is only waiting for a run that counts")
end)

test("start-of-run menu: closed for good once the run has jumped", function()
    catalog({ LASER_BURST_3 = 2 })
    sim.startRun(true)
    menuShown()
    sim.jumpArrive()
    sim.startRun(false)
    check(not menuShown(), "no menu after Continue")
end)

test("start-of-run menu: nothing to offer, nothing on screen", function()
    catalog({ LASER_BURST_3 = 1 })
    sim.startRun(true)
    check(not menuShown(), "a weapon received only once is not yet in the menu")
end)

local function saidNothingYet()
    local count = 0
    for _, toast in ipairs(apToastsForTesting()) do
        if toast.text == apT("loadout.nothing_yet", { times = apT("loadout.times.2") }) then count = count + 1 end
    end
    return count
end

test("start-of-run menu: with nothing to offer it says so once, and only for a connected run", function()
    apNotifyResetForTesting()
    apLoadoutResetToldForTesting()
    apContractResetForTesting()
    catalog({})
    sim.startRun(true)
    menuShown()
    equals(saidNothingYet(), 0, "no seed, no message")
    applySeed({ goal = { kind = "victories", count = 1 } })
    catalog({})
    sim.startRun(true)
    menuShown()
    equals(saidNothingYet(), 1, "a connected run is told why no menu opens")
    sim.startRun(true)
    menuShown()
    equals(saidNothingYet(), 1, "and only once")
    catalog({ LASER_BURST_3 = 2 })
    apLoadoutResetToldForTesting()
    apNotifyResetForTesting()
    sim.startRun(true)
    menuShown()
    equals(saidNothingYet(), 0, "a menu with something in it needs no message")
end)

test("start-of-run menu: a click gives the weapon, only one per run", function()
    catalog({ LASER_BURST_3 = 2, BEAM_2 = 2 })
    sim.startRun(true)
    menuShown()
    local before = sim.delivered()
    sim.click(apLoadoutPoint("row", "weapon", 1))
    equals(sim.delivered(), before + 1, "the weapon is delivered")
    sim.click(apLoadoutPoint("row", "weapon", 2))
    equals(sim.delivered(), before + 1, "the second weapon is refused: one per category")
    sim.renderGui()
    check(sim.drawnText(apT("loadout.chosen")), "the column says something was taken")
end)

test("start-of-run menu: the expert crew member arrives with their specialty", function()
    catalog({}, { { race = "energy", skill = "shields" } })
    sim.startRun(true)
    menuShown()
    local before = sim.player.vCrewList:size()
    sim.click(apLoadoutPoint("row", "crew", 1))
    equals(sim.player.vCrewList:size(), before + 1, "one more crew member")
    local recruit = sim.player.vCrewList[sim.player.vCrewList:size() - 1]
    equals(recruit.species, "energy", "a Zoltan")
    equals(recruit.maitrises[1], 2, "who has mastered shields")
end)

test("start-of-run menu: the first jump closes it", function()
    catalog({ LASER_BURST_3 = 2 })
    sim.startRun(true)
    check(menuShown(), "open at the start")
    sim.jumpArrive()
    check(not menuShown(), "closed after the first jump")
end)

test("start-of-run menu: Done closes it without taking anything", function()
    catalog({ LASER_BURST_3 = 2 })
    sim.startRun(true)
    menuShown()
    local before = sim.delivered()
    sim.click(apLoadoutPoint("done"))
    check(not menuShown(), "the button closes the menu")
    equals(sim.delivered(), before, "and nothing was given")
end)

test("items received outside a run: the catalog fills up, nothing arrives all at once at the start", function()
    apInventoryClear()
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    sim.started = false
    apQueueItem({ kind = "shop", bp = "LASER_BURST_3", display = "Burst Laser Mark II" })
    apQueueItem({ kind = "shop", bp = "LASER_BURST_3", display = "Burst Laser Mark II" })
    apQueueItem({ kind = "crew", race = "energy", skill = "shields", display = "Zoltan Shield Expert" })
    apDeliverPending()
    equals(apInventory.shopAvailability.LASER_BURST_3, 2, "both copies are counted")
    equals(#apInventory.crew, 1, "the crew member is in the catalog")

    local deliveredBefore = sim.delivered()
    local crewBefore = sim.player.vCrewList:size()
    sim.startRun(true)
    sim.tick(240)
    equals(sim.delivered(), deliveredBefore, "no weapon is given automatically at the start of the run")
    equals(sim.player.vCrewList:size(), crewBefore, "no crew member is added automatically")
    check(menuShown(), "everything waits in the start-of-run menu")
end)

test("start-of-run menu: the arrows change page", function()
    local weapons = {}
    for _, name in ipairs({ "LASER_BURST_3", "BEAM_2", "MISSILES_2" }) do weapons[name] = 2 end
    catalog(weapons)
    -- Seven weapons at five a page: two pages.
    for index = 1, 4 do
        sim.weaponBlueprints["TEST_WEAPON_" .. index] = 3
        apInventory.shopAvailability["TEST_WEAPON_" .. index] = 2
    end
    sim.startRun(true)
    check(menuShown(), "open")
    check(sim.drawnText(apT("loadout.page", { n = 1, total = 2 })), "page 1 of 2 at the start")
    local nextX, nextY = apLoadoutPoint("next", "weapon")
    local rightArrow = nil
    for _, drawing in ipairs(sim.draws) do
        if drawing.text == ">" and math.abs(drawing.x - nextX) < 20 and math.abs(drawing.y - nextY) < 20 then
            rightArrow = drawing
        end
    end
    check(rightArrow ~= nil, "the > is drawn where you click")
    sim.click(nextX, nextY)
    sim.renderGui()
    check(sim.drawnText(apT("loadout.page", { n = 2, total = 2 })), "the right arrow moves to page 2")
    sim.click(apLoadoutPoint("previous", "weapon"))
    sim.renderGui()
    check(sim.drawnText(apT("loadout.page", { n = 1, total = 2 })), "the left arrow goes back to page 1")
end)

local function progressiveZoltan()
    apQueueItem({ kind = "crew", race = "energy", skill = "shields", tiers = 3,
                  display = "Progressive Zoltan Crew" })
    drain()
end

local function crewRows()
    -- The text drawn in the crew column, under its title.
    local cx, cy = apLoadoutPoint("row", "crew", 1)
    local rows = {}
    for _, drawing in ipairs(sim.draws) do
        if math.abs(drawing.x - cx) < 100 and drawing.y >= cy - 30 and drawing.y < cy + 300 then
            rows[#rows + 1] = drawing.text
        end
    end
    return rows
end

test("progressive crew member: tier 1 aboard, not yet in the menu", function()
    catalog({})
    sim.startRun(true)
    local before = sim.player.vCrewList:size()
    progressiveZoltan()
    equals(sim.player.vCrewList:size(), before + 1, "a Zoltan joins the run")
    check(shownKey("crew.progress.aboard"), "and the player knows the next one will go to the menu")
    sim.startRun(true)
    check(not menuShown(), "only one copy: nothing in the menu")
end)

test("progressive crew member: tier 2 in the menu, tier 3 the expert replaces the normal one", function()
    catalog({})
    sim.startRun(true)
    progressiveZoltan()
    progressiveZoltan()
    sim.startRun(true)
    check(menuShown(), "two copies: the Zoltan is in the menu")
    local normal = crewRows()
    equals(#normal, 1, "one row for the species")

    progressiveZoltan()
    sim.startRun(true)
    menuShown()
    local expert = crewRows()
    equals(#expert, 1, "still only one row: the expert replaces the normal one")
    check(expert[1]:find(apT("crew.skill.shields"), 1, true), "and it's the shields expert")

    local before = sim.player.vCrewList:size()
    sim.click(apLoadoutPoint("row", "crew", 1))
    local recruit = sim.player.vCrewList[sim.player.vCrewList:size() - 1]
    equals(sim.player.vCrewList:size(), before + 1, "the click brings them aboard")
    equals(recruit.maitrises[1], 2, "with shields mastered")
end)

local function withCopies(copies)
    return stub("apSeedOption", function(name)
        if name == "run_start_copies" then return copies end
        return nil
    end)
end

test("run_start_copies 3: a weapon needs three copies, the empty column says so", function()
    local restore = withCopies(3)
    catalog({ LASER_BURST_3 = 2 }, { { race = "energy" } })
    sim.startRun(true)
    menuShown()
    restore()
    check(sim.drawnText(apT("loadout.empty.weapon", { times = apT("loadout.times.3") })),
        "two copies are not enough: " .. apT("loadout.empty.weapon", { times = apT("loadout.times.3") }))
    restore = withCopies(3)
    apInventory.shopAvailability.LASER_BURST_3 = 3
    sim.startRun(true)
    menuShown()
    restore()
    check(not sim.drawnText(apT("loadout.empty.weapon", { times = apT("loadout.times.3") })),
        "the third copy puts it in the menu")
end)

test("run_start_copies 1: the first copy of a weapon opens the menu", function()
    local restore = withCopies(1)
    catalog({ LASER_BURST_3 = 1 })
    sim.startRun(true)
    local shown = menuShown()
    restore()
    check(shown, "one copy is enough")
    restore = withCopies(2)
    sim.startRun(true)
    shown = menuShown()
    restore()
    check(not shown, "with the default, one copy is not")
end)

test("run_start_copies: a crew member enters the menu on that copy, the expert one copy later", function()
    for copies = 1, 3 do
        local restore = withCopies(copies)
        catalog({})
        sim.startRun(true)
        for _ = 1, copies - 1 do progressiveZoltan() end
        sim.startRun(true)
        check(not menuShown(), copies .. ": not before copy " .. copies)
        progressiveZoltan()
        sim.startRun(true)
        check(menuShown(), copies .. ": in the menu at copy " .. copies)
        local rows = crewRows()
        check(rows[1] ~= nil and not rows[1]:find(apT("crew.skill.shields"), 1, true), copies .. ": not yet the expert")
        progressiveZoltan()
        sim.startRun(true)
        menuShown()
        rows = crewRows()
        restore()
        check(rows[1] ~= nil and rows[1]:find(apT("crew.skill.shields"), 1, true) ~= nil,
            copies .. ": the expert at copy " .. (copies + 1))
    end
end)

test("menu: the goal box steps aside while a question is open", function()
    applySeed({ goal = { kind = "victories", count = 3 } })
    local restore = stub("apConnectQuestionOpen", function() return true end)
    sim.renderMenu()
    restore()
    local goalAt, shadeAt = nil, nil
    for index, draw in ipairs(sim.draws) do
        if draw.text == apT("hud.goal", { n = 3 }) then goalAt = index end
    end
    check(goalAt ~= nil, "the goal stays in its window, under the question's shade")
    sim.renderMenu()
    check(sim.drawnText(apT("hud.goal", { n = 3 })), "and it is back once the question is answered")
end)

test("start-of-run menu: behind the pause menu it does not catch clicks", function()
    catalog({ LASER_BURST_3 = 2, BEAM_2 = 2 })
    sim.startRun(true)
    menuShown()
    local before = sim.delivered()
    sim.pauseOpen = true
    sim.click(apLoadoutPoint("row", "weapon", 1))
    sim.pauseOpen = false
    equals(sim.delivered(), before, "a click meant for the pause menu gives nothing")
    sim.click(apLoadoutPoint("row", "weapon", 1))
    equals(sim.delivered(), before + 1, "once the pause menu is closed, the click works again")
end)

test("start-of-run menu: works in solo mode too", function()
    _G.apRunStartCheckForTesting = nil
    check(apSoloStart(true), "solo mode starts")
    catalog({ LASER_BURST_3 = 2 })
    sim.startRun(true)
    check(menuShown(), "a new run in solo gets the menu")
    sim.startRun(false)
    check(menuShown(), "and keeps it on Continue")
    apSoloStop()
    _G.apRunStartCheckForTesting = false
end)

test("start-of-run menu: each row shows the weapon, the drone or the race it gives", function()
    local first = next(sim.droneBlueprints)
    catalog({ LASER_BURST_3 = 2, [first] = 2 }, { { race = "energy" } })
    sim.images = {}
    sim.startRun(true)
    check(menuShown(), "open")
    local seen = {}
    for _, image in ipairs(sim.images) do seen[tostring(image.texture.name)] = image end
    check(seen[apGameData.weaponArt.LASER_BURST_3[1]] ~= nil, "the weapon's own art")
    local dronePath = apGameData.droneArt[first] or ("ship/drones/" .. first:lower() .. "_base.png")
    check(seen[dronePath] ~= nil, "the drone's picture")
    check(seen["people/energy_base.png"] ~= nil, "the race's sprite")
end)

test("start-of-run menu: a crew drone shows its sprite, a drone without a picture its drone bar icon", function()
    local saved = apGameData.droneArt
    apGameData.droneArt = { TEST_CREW_DRONE = "people/battle_base.png", TEST_ICON_DRONE = "systemUI/weapbox_icon_D_shield.png" }
    sim.droneBlueprints.TEST_CREW_DRONE, sim.droneBlueprints.TEST_ICON_DRONE = 2, 2
    catalog({ TEST_CREW_DRONE = 2, TEST_ICON_DRONE = 2 })
    sim.images = {}
    sim.startRun(true)
    check(menuShown(), "open")
    local crew, icon
    for _, image in ipairs(sim.images) do
        if image.texture.name == "people/battle_base.png" then crew = image end
        if image.texture.name == "systemUI/weapbox_icon_D_shield.png" then icon = image end
    end
    check(crew ~= nil and crew.part ~= nil and crew.part[2] < 1, "the crew drone: one frame of its sprite sheet")
    check(icon ~= nil, "the other: its drone bar icon")
    apGameData.droneArt = saved
    sim.droneBlueprints.TEST_CREW_DRONE, sim.droneBlueprints.TEST_ICON_DRONE = nil, nil
end)

test("start-of-run menu: a drone picture the game lacks falls back to the drone it draws, never to the warning sign", function()
    local saved = apGameData.droneArt
    apGameData.droneArt = { TEST_MOVED_DRONE = "ship/drones/moved_away_base.png" }
    sim.droneBlueprints.TEST_MOVED_DRONE = 2
    sim.missingImages = { ["ship/drones/moved_away_base.png"] = true }
    catalog({ TEST_MOVED_DRONE = 2 })
    sim.images = {}
    sim.startRun(true)
    check(menuShown(), "open")
    local fallback, warning
    for _, image in ipairs(sim.images) do
        if image.texture.name == "ship/drones/test_moved_drone_base.png" then fallback = image end
        if image.texture.name == "missing" then warning = image end
    end
    check(fallback ~= nil, "the drone the game itself would draw")
    check(warning == nil, "not the game's missing-file triangle")
    apGameData.droneArt = saved
    sim.droneBlueprints.TEST_MOVED_DRONE = nil
    sim.missingImages = nil
end)

local function systemsThatDoNotAllFit(limit)
    sim.hullPlaces = { [9] = true, [10] = true, [15] = true }
    _G.apInventory = { ships = {}, systemCaps = {}, blueprints = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" }, options = { system_install = 1 } })
    for _, name in ipairs({ "teleporter", "cloaking", "hacking" }) do
        apQueueItem({ kind = "cap", sys = name, n = 0, display = name .. " blueprint" })
    end
    drain()
    sim.systemLimit, sim.mainSystemsUsed = limit, 0
    sim.startRun(true)
end

test("system install: more received systems than free slots, the player picks them in the start menu", function()
    systemsThatDoNotAllFit(2)
    equals(sim.player:HasSystem(9) or sim.player:HasSystem(10) or sim.player:HasSystem(15), false,
        "no fixed order decides: nothing comes aboard by itself")
    check(menuShown(), "the start-of-run menu opens with them")
    check(sim.drawnText(apT("loadout.column.system")), "in a column of their own")
    local labels = {}
    for _, name in ipairs(apSystemInstallChoices()) do labels[#labels + 1] = apSystemLabel(name) end
    table.sort(labels)
    sim.click(apLoadoutPoint("row", "system", 2))
    equals(#apSystemInstallChoices(), 2, "one picked, a slot is still free")
    sim.click(apLoadoutPoint("row", "system", 1))
    equals(#apSystemInstallChoices(), 0, "the second slot taken, nothing more to pick")
    equals(sim.mainSystemsUsed, 2, "two systems came aboard, the third waits for a store")
    sim.systemLimit, sim.mainSystemsUsed, sim.hullPlaces = nil, nil, nil
end)

test("system install: when they all fit, they all come aboard without asking", function()
    systemsThatDoNotAllFit(8)
    check(sim.player:HasSystem(9) and sim.player:HasSystem(10) and sim.player:HasSystem(15), "all three aboard")
    equals(#apSystemInstallChoices(), 0, "nothing to choose")
    sim.systemLimit, sim.mainSystemsUsed, sim.hullPlaces = nil, nil, nil
end)

test("system install: the choice is still there after a Continue", function()
    systemsThatDoNotAllFit(1)
    sim.startRun(false)
    sim.tick(1)
    equals(#apSystemInstallChoices(), 3, "the run's save keeps the systems to choose from")
    sim.systemLimit, sim.mainSystemsUsed, sim.hullPlaces = nil, nil, nil
end)

local MEDBAY, CLONEBAY = 5, 13

local function bayBlueprints(names, mode)
    _G.apInventory = { ships = {}, systemCaps = {}, blueprints = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" }, options = { system_install = mode or 1 } })
    for _, name in ipairs(names) do
        apQueueItem({ kind = "cap", sys = name, n = 0, display = name .. " blueprint" })
    end
    drain()
    sim.hullPlaces = { [MEDBAY] = true, [CLONEBAY] = true }
    sim.systemLimit, sim.mainSystemsUsed = 8, 0
end

local function baysDone()
    sim.systemLimit, sim.mainSystemsUsed, sim.hullPlaces = nil, nil, nil
    sim.player._systemsHeld = nil
end

test("system install: a Clone Bay blueprint on a Medbay ship is a swap the start menu offers, never forced", function()
    bayBlueprints({ "clonebay" })
    sim.player._systemsHeld = { [MEDBAY] = true }
    sim.startRun(true)
    check(sim.player:HasSystem(MEDBAY) and not sim.player:HasSystem(CLONEBAY), "nothing swapped by itself")
    equals(table.concat(apSystemInstallChoices(), ","), "clonebay", "the Clone Bay is offered")
    check(menuShown(), "the start menu opens for it")
    -- The row wraps the label on two lines: the Medbay only shows up there as the one replaced.
    check(sim.drawnText(apSystemLabel("medbay")), "and the menu says it replaces the Medbay")
    sim.click(apLoadoutPoint("row", "system", 1))
    check(sim.player:HasSystem(CLONEBAY) and not sim.player:HasSystem(MEDBAY), "picked: the Clone Bay takes its place")
    equals(#apSystemInstallChoices(), 0, "and the Medbay is not offered back")
    baysDone()
end)

test("system install: both bays received and neither aboard, the start menu offers one or the other", function()
    bayBlueprints({ "medbay", "clonebay" })
    sim.startRun(true)
    check(not sim.player:HasSystem(MEDBAY) and not sim.player:HasSystem(CLONEBAY), "the fixed order does not pick")
    equals(#apSystemInstallChoices(), 2, "both are offered")
    check(menuShown(), "the start menu opens for them")
    local row = apSystemLabel("clonebay") < apSystemLabel("medbay") and 1 or 2
    sim.click(apLoadoutPoint("row", "system", row))
    check(sim.player:HasSystem(CLONEBAY), "the Clone Bay comes aboard")
    equals(#apSystemInstallChoices(), 0, "and the Medbay is no longer offered")
    baysDone()
end)

test("system install immediately: during a run, a short event asks before the Clone Bay replaces the Medbay", function()
    bayBlueprints({}, 2)
    sim.player._systemsHeld = { [MEDBAY] = true }
    sim.startRun(true)
    sim.jumpArrive()
    sim.tick(2)
    sim.loadedEvents = {}
    apQueueItem({ kind = "cap", sys = "clonebay", n = 0, display = "Clone Bay blueprint" })
    drain()
    sim.tick(130)
    local asked = 0
    for _, name in ipairs(sim.loadedEvents) do
        if name == "AP_SWAP_TO_CLONEBAY" then asked = asked + 1 end
    end
    equals(asked, 1, "the player is asked once")
    check(sim.player:HasSystem(MEDBAY), "keeping the Medbay changes nothing")
    sim.gameEvent("AP_SWAP_TO_CLONEBAY_DO")
    check(sim.player:HasSystem(CLONEBAY) and not sim.player:HasSystem(MEDBAY), "replace: the Clone Bay is aboard")
    baysDone()
end)

test("start-of-run menu: each weapon says its power and numbers, the store's text on hover", function()
    catalog({ LASER_BURST_3 = 2, MISSILES_2 = 2 })
    sim.blueprintStats = {
        LASER_BURST_3 = { power = 2, shots = 3, cooldown = 12, missiles = 0, damage = { iDamage = 1 } },
        MISSILES_2 = { power = 1, shots = 1, cooldown = 14, missiles = 1, damage = { iDamage = 2 } },
    }
    sim.rarityFor("LASER_BURST_3", 5).description = sim.textString("Fires three shots.")
    sim.startRun(true)
    check(menuShown(), "the menu is open")
    check(sim.drawnText(apT("loadout.power", { n = 2 })), "the burst laser's power on its row")
    check(sim.drawnText(apT("loadout.power", { n = 1 })), "and the missile launcher's")
    local x, y = apLoadoutPoint("row", "weapon", 1)
    local mouse = Hyperspace.Mouse
    Hyperspace.Mouse = { position = { x = x, y = y } }
    sim.renderGui()
    Hyperspace.Mouse = mouse
    check(sim.drawnText("Fires three shots."), "hovering shows the store's description")
    check(sim.drawnText(apT("loadout.power", { n = 2 }) .. ", "
        .. apT("loadout.weapon.stats", { damage = 1, shots = 3, cooldown = 12 })), "and all its numbers")
    x, y = apLoadoutPoint("row", "weapon", 2)
    Hyperspace.Mouse = { position = { x = x, y = y } }
    sim.renderGui()
    Hyperspace.Mouse = mouse
    check(sim.drawnText(apT("loadout.power", { n = 1 }) .. ", "
        .. apT("loadout.weapon.missile", { damage = 2, shots = 1, cooldown = 14 })), "a missile launcher says it uses missiles")
    sim.blueprintStats = nil
end)

test("Multiverse ship without Oxygen: the start menu offers it for free, even without System Install", function()
    _G.apInventory = { ships = {}, systemCaps = {}, blueprints = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" } })
    sim.hullPlaces = { [2] = true }
    sim.systemLimit, sim.mainSystemsUsed = 8, 0
    sim.startRun(true)
    equals(sim.player:HasSystem(2), false, "not put aboard by itself: the player may leave it")
    equals(table.concat(apSystemInstallChoices(), ","), "oxygen", "offered in the start-of-run menu")
    check(menuShown(), "the menu opens for it")
    sim.click(apLoadoutPoint("row", "system", 1))
    check(sim.player:HasSystem(2), "picked: Oxygen comes aboard")
    sim.systemLimit, sim.mainSystemsUsed, sim.hullPlaces = nil, nil, nil
end)

test("a ship that starts with Oxygen is offered nothing", function()
    _G.apInventory = { ships = {}, systemCaps = {}, blueprints = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" } })
    sim.hullPlaces = { [2] = true }
    sim.player._systemsHeld = { [2] = true }
    sim.startRun(true)
    equals(#apSystemInstallChoices(), 0, "Oxygen is already aboard")
    sim.hullPlaces = nil
end)

local function profileSeedChange()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.profiles.on = true
    sim.net.calls = {}
    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })
    sim.quitCalled = false
end

test("save profiles: in every language each word of the seed question stays inside its button", function()
    profileSeedChange()
    for _, lang in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(lang, "test")
        sim.renderMenu()
        local yes, no = apConnectAreaForTesting("resetYes"), apConnectAreaForTesting("resetNo")
        for _, pair in ipairs({ { yes, "reset.yes.profile" }, { no, "reset.no" } }) do
            local word = apUi.upper(apT(pair[2]))
            check(sim.drawnText(word), lang .. ": " .. word .. " is drawn")
            check(apUi.width(apUi.FONT_BUTTON, word) <= pair[1].w - 8, lang .. ": " .. word .. " fits its button")
        end
        check(yes.y + yes.h <= no.y or yes.x + yes.w <= no.x, lang .. ": the two buttons do not overlap")
    end
    apLangSet("en", "test")
end)

test("save profiles: a new seed gets its own save, the current one is kept, nothing is erased", function()
    profileSeedChange()
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("reset.yes.profile"))), "the question offers the seed's own save")
    for y = 150, 400 do
        sim.click(640 - 200, y)
        if sim.quitCalled then break end
    end
    equals(sim.netCalls("RequestProfileReset"), 0, "nothing is wiped")
    equals(sim.netCalls("SwitchProfile"), 1, "the switch is asked for")
    check(tostring(sim.profiles.pending):find("^seed%-") ~= nil, "to this seed's save: " .. tostring(sim.profiles.pending))
    check(sim.quitCalled, "and FTL closes to load it")
    sim.profiles.on = false
end)

test("save profiles: the Saves menu lists the saves, loads one and archives another after a confirmation", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.profiles.on = true
    sim.profiles.ids = { "main", "seed-1", "solo" }
    sim.profiles.details["seed-1.label"] = "Navigator on archipelago.gg"
    sim.profiles.details["seed-1.checks"] = "12/151"
    sim.profiles.details["seed-1.last"] = "2026-10-25 22:10"
    sim.started = false
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("saves.button"))), "the home screen has a Saves button")
    check(apSavesOpen(), "it opens")
    check(apSavesIsOpen(), "and stays open")
    sim.renderMenu()
    check(sim.drawnText("Navigator on archipelago.gg"), "each save says whose it is")
    check(sim.drawnText(apT("saves.checks", { checks = "12/151" })), "how far it went")
    check(sim.drawnText(apT("saves.last", { date = "2026-10-25 22:10" })), "and when it was played")
    check(sim.drawnText(apT("saves.current")), "the one in use is marked")
    check(sim.drawnText(apT("saves.solo")), "solo mode has its own")
    -- Rows: main (in use), seed-1, solo. Archive solo twice, then load seed-1.
    local archive3 = { x = 250 + 780 - 20 - 112 + 5, y = 160 + 96 + 2 * 58 + 15 }
    sim.click(archive3.x, archive3.y)
    equals(#sim.profiles.archived, 0, "a first click only asks to confirm")
    sim.renderMenu()
    check(sim.drawnText(apT("saves.archive.sure")), "and says so")
    sim.click(archive3.x, archive3.y)
    equals(sim.profiles.archived[1], "solo", "the second click archives it")
    sim.quitCalled = false
    sim.click(250 + 780 - 20 - 230 + 5, 160 + 96 + 58 + 15)
    equals(sim.profiles.pending, "seed-1", "Load asks for that save")
    check(sim.quitCalled, "and FTL closes to load it")
    apSavesCloseForTesting()
    sim.profiles.on = false
    sim.profiles.ids = { "main" }
end)

test("save profiles: Escape closes the Saves menu, connected or not, its archive question first", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.profiles.on = true
    sim.profiles.ids = { "main", "seed-1", "solo" }
    sim.started = false
    for _, connected in ipairs({ false, true }) do
        if connected then applySeed({}) end
        sim.renderMenu()
        check(apSavesOpen(), "it opens")
        local archive3 = { x = 250 + 780 - 20 - 112 + 5, y = 160 + 96 + 2 * 58 + 15 }
        sim.click(archive3.x, archive3.y)
        sim.keyDown(27)
        check(apSavesIsOpen(), "Escape drops the archive question, the window stays")
        sim.keyDown(27)
        check(not apSavesIsOpen(), "a second Escape closes it" .. (connected and " (connected)" or ""))
    end
    apSavesCloseForTesting()
    sim.profiles.on = false
    sim.profiles.ids = { "main" }
end)

test("save profiles: an older module has no Saves menu and keeps the old reset", function()
    sim.profiles.on = false
    apConnectResetForTesting()
    sim.started = false
    sim.renderMenu()
    check(not sim.drawnText(apT("saves.button")), "no Saves button")
    check(not apSavesOpen(), "nothing to open")
end)

test("save profiles: each save remembers its own seed, the first one keeps the old key", function()
    sim.profiles.on = true
    sim.profiles.current = "seed-7"
    apNetRememberSeed(4242)
    equals(sim.durable["ap_seed_tag@seed-7"], "4242", "this save's seed")
    sim.profiles.current = "main"
    equals(apNetSeedTag() == 4242, false, "the first save does not take it")
    apNetRememberSeed(1111)
    equals(sim.durable["ap_seed_tag"], "1111", "the first save keeps the key it always had")
    sim.profiles.current = "seed-7"
    equals(apNetSeedTag(), 4242, "and each finds its own back")
    sim.profiles.current = "main"
    sim.profiles.on = false
end)

local function profileConnect(hash)
    apNetResetForTesting()
    sim.net.calls = {}
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = 2, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = { ["shop:1"] = "Archipelago Shop 1" }, seed_hash = hash } })
    sim.net.connected = true
    sim.tick(1)
end

local function profileStart(current)
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.profiles.on = true
    sim.profiles.current = current
    sim.profiles.pending = nil
    sim.started = false
    sim.durable = {}
    sim.quitCalled = false
end

local function profileEnd()
    sim.profiles.on = false
    sim.profiles.current = "main"
    sim.profiles.pending = nil
    sim.durable = {}
    apSeedChangeAcknowledged()
end

test("save profiles: a save that belongs to a seed asks on another seed, even with no progress (Windows b, e)", function()
    profileStart("seed-1")
    profileConnect("seed-A")
    check(not apSeedChangeLeftovers(), "a new save takes its first seed without asking")
    check(apNetSeedTag() ~= 0, "and keeps it")
    profileConnect("seed-B")
    check(apSeedChangeLeftovers(), "another seed on it: the question, though nothing was played")
    profileEnd()
end)

test("save profiles: keeping the save leaves the other seed out, nothing renamed (Windows c)", function()
    profileStart("main")
    profileConnect("seed-A")
    local mine = apNetSeedTag()
    sim.profiles.details["main.label"] = "Navigator on A"
    profileConnect("seed-B")
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("reset.no"))), "the question is up")
    sim.net.calls = {}
    sim.click(700, 385)
    equals(sim.netCalls("Connect"), 0, "keeping does not connect the other seed")
    equals(apNetSeedTag(), mine, "the save keeps its seed")
    equals(sim.profiles.details["main.label"], "Navigator on A", "and its name")
    check(not sim.quitCalled, "FTL stays open")
    profileEnd()
end)

test("save profiles: solo from another save offers solo's own save (Windows d)", function()
    profileStart("main")
    sim.renderMenu()
    local solo = apConnectAreaForTesting("solo")
    sim.click(solo.x + 5, solo.y + 5)
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("reset.yes.profile"))), "solo asks to use its own save")
    check(sim.drawnText(apUi.upper(apT("question.solo_save.title"))), "under a solo title")
    check(not sim.drawnText(apUi.upper(apT("question.seed.title"))), "not as if the seed had changed")
    local yes = apConnectAreaForTesting("resetYes")
    sim.click(yes.x + 5, yes.y + 5)
    equals(sim.profiles.pending, "solo", "the switch goes to the solo save")
    check(sim.quitCalled, "FTL closes to load it")
    profileEnd()
end)

test("save profiles: loading another save from solo does not start solo again there (Windows)", function()
    profileStart("solo")
    sim.durable["ap_solo_active"] = "1"
    apSavesSwitch("main")
    equals(sim.durable["ap_solo_active"], "0", "solo will not resume on the save just loaded")
    apSavesSwitch("solo")
    equals(sim.durable["ap_solo_active"], "1", "going back to the solo save resumes it")
    profileEnd()
end)

test("sector locks: the same pass sent again is still one pass", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    apQueueItem({ kind = "pass", bp = "PLAYER_SHIP_HARD", index = 4, display = "Sector Pass (The Kestrel)" })
    sim.tick(60)
    apQueueItem({ kind = "pass", bp = "PLAYER_SHIP_HARD", index = 4, display = "Sector Pass (The Kestrel)" })
    sim.tick(60)
    equals(_G.apInventory.passes.PLAYER_SHIP_HARD, 1, "one pass, not two")
    _G.apInventory.passes, _G.apInventory.passIndices = nil, nil
end)

test("sector skip: a skipped sector opens the start-of-run menu again for one more pick", function()
    apInventoryClear()
    apInventory.shopAvailability.LASER_BURST_3 = 2
    apContractResetForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = 3
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sim.starMap.currentLoc = sim.makeLocation()
    sim.jumpArrive()
    sim.renderGui()
    sim.click(apLoadoutPoint("row", "weapon", 1))
    sim.click(apLoadoutPoint("done"))
    check(not apLoadoutOpen(), "first pick made, menu closed")
    sim.starMap.worldLevel = 1
    sim.starMap.currentLoc = sim.makeLocation()
    sim.jumpArrive()
    sim.renderGui()
    check(apLoadoutOpen(), "the skip gives one more pick")
    sim.starMap.worldLevel = 0
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = nil
end)

test("sector skip: the extra pick says so, stays open when there is no room, and ends with the menu", function()
    apInventoryClear()
    apInventory.shopAvailability.LASER_BURST_3 = 2
    apContractResetForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.startRun(true)
    sim.renderGui()
    sim.click(apLoadoutPoint("done"))
    _G.apLoadoutExtraPick = true
    sim.jumpArrive()
    sim.renderGui()
    check(sim.drawnText(apT("loadout.hint.extra")), "the menu says it is the extra pick")
    local restore = stub("apEquipmentHasRoom", function() return false end)
    sim.clearLog()
    sim.click(apLoadoutPoint("row", "weapon", 1))
    check(sim.logged("cannot take") == false and apLoadoutOpen(), "no room: nothing taken, the menu stays")
    local said = false
    for _, line in ipairs(sim.screen) do
        if line:find(apT("loadout.no_room", { name = "" }):sub(1, 12), 1, true) then said = true end
    end
    check(said, "and the player is told why")
    restore()
    sim.click(apLoadoutPoint("done"))
    check(not apLoadoutOpen(), "closed with Finish")
    sim.jumpArrive()
    sim.renderGui()
    check(not apLoadoutOpen(), "closed with Finish, the extra pick is gone: it never comes back beacon after beacon")
end)

test("sector skip: the extra pick has its own title, is one pick only, and survives a Continue", function()
    apInventoryClear()
    apInventory.shopAvailability.LASER_BURST_3 = 2
    apInventory.shopAvailability.LASER_BURST_2 = 2
    apContractResetForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.startRun(true)
    sim.renderGui()
    check(sim.drawnText(apT("loadout.title")), "a new run opens the start-of-run menu")
    sim.click(apLoadoutPoint("done"))
    _G.apLoadoutExtraPick = true
    sim.jumpArrive()
    sim.renderGui()
    check(sim.drawnText(apT("loadout.title.extra")), "the extra pick is titled as the sector skip bonus")
    check(not sim.drawnText(apT("loadout.title")), "not as the start of the run")
    sim.startRun(false)
    sim.renderGui()
    check(apLoadoutOpen() and sim.drawnText(apT("loadout.title.extra")), "a Continue brings back the bonus, still titled so")
    check(sim.drawnText(apT("loadout.hint.extra")), "with its own line under the title")
    sim.click(apLoadoutPoint("row", "weapon", 1))
    check(sim.logged("taken for this run"), "the pick is made")
    check(not apLoadoutOpen(), "one pick and the bonus is over, the other columns are not free picks")
    sim.renderGui()
    check(not sim.drawnText(apT("loadout.hint")), "the start-of-run line never comes back")
end)

test("save profiles: a refused seed does not rename the save in use", function()
    sim.profiles.on = true
    sim.profiles.current = "seed-1"
    sim.profiles.details = { ["seed-1.label"] = "Captain on A", ["seed-1.checks"] = "9/163" }
    apContractResetForTesting()
    local restore = stub("apOwnSlotName", function() return "Navigator" end)
    apSavesDescribe()
    equals(sim.profiles.details["seed-1.label"], "Captain on A", "no seed loaded, the name stays")
    sim.profiles.current = "main"
    sim.profiles.details["main.label"] = "Captain on A"
    apSavesDescribe()
    equals(sim.profiles.details["main.label"], "Captain on A", "the first save too")
    sim.profiles.current = "seed-1"
    applySeed({ goal = { kind = "victories", count = 1 }, seed_hash = "another-seed" })
    apSavesDescribe()
    equals(sim.profiles.details["seed-1.label"], "Captain on A", "another seed's slot does not take this save")
    equals(sim.profiles.details["seed-1.checks"], "9/163", "nor its checks")
    sim.profiles.current = apSavesIdFor(apSeedFingerprint(), false, "Navigator")
    apSavesDescribe()
    equals(sim.profiles.details[sim.profiles.current .. ".label"] ~= nil, true, "its own save does")
    restore()
    sim.profiles.on = false
end)

test("save profiles: two slots of one seed get a save each", function()
    sim.profiles.on = true
    sim.profiles.pending = nil
    sim.profiles.current = "seed-1"
    sim.profiles.details = {}
    apContractResetForTesting()
    applySeed({ goal = { kind = "victories", count = 1 }, seed_hash = "shared-seed" })
    local seed = apSeedFingerprint()
    local captain = apSavesIdFor(seed, false, "Captain")
    check(captain ~= apSavesIdFor(seed, false, "Navigator"), "the slot is part of the save's name")
    sim.profiles.current = captain
    local restore = stub("apOwnSlotName", function() return "Captain" end)
    apSavesDescribe()
    restore()
    equals(sim.profiles.details[captain .. ".slot"], "Captain", "the save remembers its slot")
    check(apSavesOtherSlot("Navigator"), "the other slot is told apart")
    check(not apSavesOtherSlot("Captain"), "its own slot is at home")
    restore = stub("apOwnSlotName", function() return "Navigator" end)
    sim.profiles.details[captain .. ".label"] = "Captain on A"
    apSavesDescribe()
    restore()
    equals(sim.profiles.details[captain .. ".label"], "Captain on A", "the other slot cannot rename it")
    sim.profiles.current = "main"
    sim.profiles.details["main.slot"] = "Captain"
    sim.profiles.details["main.label"] = "Captain on A"
    restore = stub("apOwnSlotName", function() return "Navigator" end)
    apSavesDescribe()
    equals(sim.profiles.details["main.label"], "Captain on A", "the first save neither")
    sim.profiles.details["main.slot"] = nil
    sim.profiles.pending = "seed-9"
    apSavesDescribe()
    restore()
    equals(sim.profiles.details["main.label"], "Captain on A", "nor a slot on its way to another save")
    sim.profiles.pending = nil
    sim.profiles.on = false
end)

test("save profiles: a save named after its seed alone stays with the slot that played it", function()
    sim.profiles.on = true
    sim.profiles.details = { ["seed-5.label"] = "Captain on A" }
    equals(apSavesIdFor(5, false, "Captain"), "seed-5", "its slot finds it")
    check(apSavesIdFor(5, false, "Navigator") ~= "seed-5", "the other slot gets its own")
    sim.profiles.on = false
end)

test("save profiles: the first save is found again by its slot, not made twice", function()
    sim.profiles.on = true
    sim.profiles.current = "seed-5-77"
    sim.profiles.ids = { "main", "seed-5-77" }
    sim.profiles.details = { ["main.slot"] = "Captain", ["seed-5-77.slot"] = "Navigator" }
    local tag = stub("apNetSeedTagOf", function(id) return (id == "main" or id == "seed-5-77") and 5 or 0 end)
    equals(apSavesIdFor(5, false, "Captain"), "main", "Captain goes back to the first save")
    equals(apSavesIdFor(5, false, "Navigator"), "seed-5-77", "Navigator to its own")
    check(apSavesIdFor(6, false, "Captain") ~= "main", "on another seed, the same name is another save")
    check(apSavesIdFor(5, false, "Third") ~= "main", "a third slot gets a save of its own")
    tag()
    sim.profiles.ids = {}
    sim.profiles.on = false
end)

test("save profiles: another slot of the same seed asks the question, and keeping leaves the save alone", function()
    sim.profiles.on = true
    sim.profiles.pending = nil
    sim.profiles.details = {}
    apContractResetForTesting()
    local tag = stub("apNetSeedTag", function() return apSeedFingerprint({ hash = "shared-seed" }) end)
    local online = stub("apNetConnected", function() return true end)
    sim.profiles.current = "seed-1"
    sim.profiles.details["seed-1.slot"] = "Captain"
    sim.profiles.details["seed-1.label"] = "Captain on A"
    apApplySlotData({ contract = 3, goal = { kind = "victories", count = 1 }, seed_hash = "shared-seed",
                      kinds = {}, kinds_required = {}, loc = {}, items = {} }, "Navigator")
    check(apSeedChangeLeftovers(), "the question is asked")
    equals(apSeedChangeSlot(), "Navigator", "for that slot")
    apSeedChangeAcknowledged()
    apSavesDescribe()
    equals(sim.profiles.details["seed-1.label"], "Captain on A", "the save keeps its name")
    online()
    tag()
    sim.profiles.on = false
end)

test("slots of one seed: each counts its own items, and the old count stays with the save that played it", function()
    apContractResetForTesting()
    applySeed({ goal = { kind = "victories", count = 1 }, seed_hash = "shared-seed" })
    local base = "ap_items_done_" .. tostring(apSeedFingerprint())
    local slot = stub("apOwnSlotName", function() return "Captain" end)
    apNetRemember(base, 4)
    local captain = apNetSlotKey(base)
    check(captain ~= base, "the slot is in the key")
    equals(apNetRecall(captain), 4, "the old count moves to the slot")
    equals(apNetRecall(base), 0, "and leaves the seed's name")
    slot()
    slot = stub("apOwnSlotName", function() return "Navigator" end)
    check(apNetSlotKey(base) ~= captain, "the other slot has its own")
    equals(apNetRecall(apNetSlotKey(base)), 0, "starting from zero")
    apNetRemember(base, 7)
    sim.profiles.on = true
    sim.profiles.current = "seed-1-99"
    apNetSlotKey(base)
    equals(apNetRecall(base), 7, "a save with its slot in its name never takes an old count")
    sim.profiles.on = false
    slot()
end)

test("save profiles: the panel comes back on the slot of the save loaded, not the last one connected", function()
    sim.profiles.on = true
    sim.profiles.current = "seed-1"
    sim.profiles.details = { ["seed-1.slot"] = "Captain", ["seed-1.uri"] = "other.host", ["seed-1.port"] = "1234" }
    sim.net.last = { uri = "localhost:38281", slot = "Navigator" }
    apContractResetForTesting()
    sim.renderGui()
    sim.hangarOpen = true
    sim.renderMenu()
    sim.hangarOpen = false
    local place = apSavesLastPlace()
    equals(place.slot, "Captain", "the save knows its slot")
    sim.renderMenu()
    sim.renderMenu()
    equals(apConnectState().slot, "Captain", "the slot field follows")
    equals(apConnectState().uri, "other.host", "and the address")
    equals(apConnectState().port, "1234", "and the port")
    sim.profiles.on = false
end)

test("seed question: nothing behind it answers until it is answered, New Game included", function()
    sim.net.last = { uri = "", slot = "" }
    sim.profiles.on = true
    sim.profiles.current = "seed-1"
    apContractResetForTesting()
    local leftovers = stub("apSeedChangeLeftovers", function() return true end)
    sim.renderMenu()
    equals(sim.fireForTesting("ON_MOUSE_L_BUTTON_DOWN", 1078, 364), Defines.Chain.PREEMPT, "a click on New Game stops here")
    equals(sim.fireForTesting("ON_KEY_DOWN", Defines.SDL.KEY_RETURN), Defines.Chain.PREEMPT, "and so does a key")
    leftovers()
    apSeedChangeAcknowledged()
    sim.renderMenu()
    equals(sim.fireForTesting("ON_MOUSE_L_BUTTON_DOWN", 1078, 364), Defines.Chain.CONTINUE, "once answered, the menu works")
    sim.profiles.on = false
end)

test("seed question: its own save connects at the next launch, once, automatic connection off", function()
    apNetRemember("ap_autoconnect", 0)
    apNetRemember("ap_relaunch_connect", 1)
    sim.net.last = { uri = "localhost:38281", slot = "Captain" }
    apConnectResetAutoForTesting()
    apContractResetForTesting()
    local connected = 0
    local tried = stub("apConnectNow", function() connected = connected + 1 end)
    sim.mainMenu()
    sim.renderGui()
    sim.renderMenu()
    tried()
    equals(connected, 1, "it connects by itself")
    equals(apNetRecall("ap_relaunch_connect"), 0, "and only for that launch")
end)

test("closing FTL for a save: the screen says so for a few frames first, and the link is closed before", function()
    apQuitDelayForTesting(0.05)
    sim.quitCalled = false
    apQuitSoon(apT("saves.relaunch"), true)
    sim.renderMenu()
    check(not sim.quitCalled, "FTL is still open")
    check(sim.drawnText(apT("saves.relaunch")), "and says what happens")
    check(sim.drawnText(apT("restart.wait")), "and that it can take a while")
    local clicksBefore = sim.netCalls("ConnectSlot")
    sim.click(130, 586)
    equals(sim.netCalls("ConnectSlot"), clicksBefore, "and nothing on the menu answers meanwhile")
    for _ = 1, 8 do sim.renderMenu() end
    check(sim.quitCalled, "then it closes")
    equals(sim.netCalls("Disconnect") > 0, true, "the connection went first")
    apQuitDelayForTesting(0)
end)
