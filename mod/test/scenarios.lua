local passed, failed = 0, 0
local failures = {}
local currentTest = "?"

local function check(condition, description)
    if condition then
        passed = passed + 1
    else
        failed = failed + 1
        failures[#failures + 1] = currentTest .. " : " .. description
    end
    return condition
end

local function equals(actual, expected, description)
    return check(actual == expected,
        description .. " (expected " .. tostring(expected) .. ", got " .. tostring(actual) .. ")")
end

local function utf8Valid(text)
    local i, n = 1, #text
    while i <= n do
        local byte = text:byte(i)
        local extra
        if byte < 0x80 then extra = 0
        elseif byte >= 0xF0 then extra = 3
        elseif byte >= 0xE0 then extra = 2
        elseif byte >= 0xC0 then extra = 1
        else return false end
        if i + extra > n then return false end
        for k = 1, extra do
            local c = text:byte(i + k)
            if c == nil or c < 0x80 or c >= 0xC0 then return false end
        end
        i = i + extra + 1
    end
    return true
end

local FROZEN_GLOBALS = {}
for name, value in pairs(_G) do
    if type(name) == "string" and name:match("^ap") and type(value) == "function" then
        FROZEN_GLOBALS[name] = value
    end
end

local function restoreGlobals()
    local touched = {}
    for name, original in pairs(FROZEN_GLOBALS) do
        if rawget(_G, name) ~= original then
            touched[#touched + 1] = name
            _G[name] = original
        end
    end
    return touched
end

local function test(name, body)
    restoreGlobals()
    currentTest = name
    sim.currentTestName = name
    sim.reset()
    local seed = 0
    for i = 1, #name do
        seed = (seed * 31 + name:byte(i)) % 2147483647
    end
    math.randomseed(seed)
    if _G.apForgetChecksForTesting then _G.apForgetChecksForTesting() end
    if _G.apShopGiftsResetForTesting then _G.apShopGiftsResetForTesting() end
    if _G.apFillerResetForTesting then _G.apFillerResetForTesting() end
    if _G.apContractResetForTesting then _G.apContractResetForTesting() end
    if _G.apInventoryResetForTesting then _G.apInventoryResetForTesting() end
    if _G.apVictoriesResetForTesting then _G.apVictoriesResetForTesting() end
    if _G.apNotifyResetForTesting then _G.apNotifyResetForTesting() end
    if _G.apNetResetForTesting then _G.apNetResetForTesting() end
    if _G.apSoloResetForTesting then _G.apSoloResetForTesting() end
    _G.apRunStartCheckForTesting = false
    _G.apShipCheckForTesting = false
    local ok, err = pcall(body)
    if not ok then
        failed = failed + 1
        failures[#failures + 1] = name .. " : ERROR - " .. tostring(err)
    end
end

local function stub(name, replacement)
    local previous = _G[name]
    _G[name] = replacement
    return function() _G[name] = previous end
end

-- Like the game: a jump, then the ticks after it, when weapons and drones come aboard.
local function drain(times)
    for _ = 1, (times or 3) do
        sim.jumpArrive()
        sim.tick(2)
    end
    apNotifyFlushForTesting()
end

local CONTRACT = 2

local function applySeed(fields, slotName)
    local seed = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = {},
    }
    for key, value in pairs(fields or {}) do
        seed[key] = value
    end
    local accepted = apApplySlotData(seed, slotName)
    check(accepted ~= false, "the test seed is accepted by the contract")
    if accepted ~= false and _G.apRunSeedForTesting then apRunSeedForTesting(apSeedFingerprint()) end
    return accepted
end

local function shownKey(key, params)
    local expected = apT(key, params)
    local longest = ""
    for piece in expected:gmatch("[^{}]+") do
        local trimmed = piece:gsub("^%s+", ""):gsub("%s+$", "")
        if #trimmed > #longest then
            longest = trimmed
        end
    end
    if #longest < 3 then
        longest = expected
    end
    return sim.shown(longest)
end

local function crewCount()
    local alive = 0
    local crew = sim.player.vCrewList
    for i = 0, crew:size() - 1 do
        if not crew[i].bDead then alive = alive + 1 end
    end
    return alive
end

test("all modules load without error", function()
    equals(_G.__syntaxErrors, nil, "no syntax error")
    equals(_G.__loadErrors, nil, "no load error")
    check(type(_G.apQueueItem) == "function", "filler exposes apQueueItem")
    check(type(_G.apDeliverEquipment) == "function", "equipment exposes apDeliverEquipment")
    check(type(_G.apApplyShopRules) == "function", "shop exposes apApplyShopRules")
    check(type(_G.apDeathLinkReceive) == "function", "deathlink exposes apDeathLinkReceive")
    check(type(_G.apEnergyLinkContribute) == "function", "energylink exposes apEnergyLinkContribute")
end)

test("language: defaults to English", function()
    apLangResolve(nil)
    equals(_G.apLang.code, "en", "falls back to English")
    equals(apT("energylink.empty"), _G.apLangTables.en["energylink.empty"],
           "the string really comes from the English table")
end)

test("changing FTL's language is picked up back at the menu, without restarting the game", function()
    sim.gameLanguage = "en"
    apLangResolve(nil)
    sim.gameLanguage = "fr"
    sim.mainMenu()
    sim.clearLog()
    apLangStatus()
    check(sim.logged("language fr (jeu)"), "going through the menu was enough")
end)

test("a language requested by the seed overrides the game setting", function()
    sim.gameLanguage = "en"
    apLangResolve("es")
    sim.gameLanguage = "fr"
    sim.mainMenu()
    sim.clearLog()
    apLangStatus()
    check(sim.logged("language es (yaml)"), "the seed's choice sticks")
    apLangResolve(nil)
end)

test("language: a French game gives a French mod", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    equals(_G.apLang.code, "fr", "the game's language is picked up")
    equals(_G.apLang.source, "jeu", "and the source is recorded")
    equals(apT("energylink.empty"), _G.apLangTables.fr["energylink.empty"],
           "the string really comes from the French table")
    check(apT("energylink.empty") ~= _G.apLangTables.en["energylink.empty"],
          "and it's not the same as in English")
    sim.gameLanguage = ""
end)

test("language: a system is named the way the game names it, not by its id", function()
    equals(apSystemLabel("medbay"), "Medbay", "the game's name")
    equals(apSystemLabel("shields"), "Shields", "and not the id")
    equals(apSystemLabel("weapons"), "Weapon Control",
           "even when the two have nothing in common")
end)

test("language: a name that's too long is truncated between two characters, never mid-character", function()
    equals(apTruncate("Navigator", 12), "Navigator", "a short name passes through unchanged")
    equals(apTruncate("Navigator123", 12), "Navigator123", "exactly twelve characters too")
    equals(apTruncate("Navigator1234", 12), "Navigator12.", "thirteen get cut and marked")

    local accents = string.rep("é", 11)
    local truncated = apTruncate(accents, 12)
    equals(truncated, accents, "eleven accented characters fit, despite twenty-two bytes")

    local long = string.rep("é", 20)
    truncated = apTruncate(long, 12)
    equals(#truncated, 23, "eleven two-byte characters, plus the dot")
    check(truncated:sub(-1) == ".", "and the cut is marked")
    check(utf8Valid(truncated), "and the result is still valid UTF-8")

    check(not utf8Valid(long:sub(1, 11) .. "."),
          "whereas cutting at the byte, like before, produces invalid UTF-8")
end)

test("language: an achievement carries the name the game gives it", function()
    equals(apAchievementLabel("ACH_SECTOR_5"), "Just Getting Started", "the game's name")
    equals(apAchievementLabel("ACH_DOES_NOT_EXIST"), "ACH_DOES_NOT_EXIST",
           "and the id as a fallback, better than a blank")
    equals(apAchievementLabel(nil), "?", "nil breaks nothing")
end)

test("language: a system unknown to the game keeps its id instead of a blank", function()
    equals(apSystemLabel("a_system_that_does_not_exist"), "a_system_that_does_not_exist",
           "falls back to the id")
    equals(apSystemLabel(nil), "?", "nil breaks nothing")
end)

test("language: a quantity of one puts the sentence in the singular", function()
    apLangResolve("fr")
    equals(apT("hud.goal", { n = 1 }), "Battre le vaisseau amiral", "goal in the singular")
    equals(apT("hud.goal", { n = 3 }), "Battre le vaisseau amiral 3 fois", "and plural beyond that")
    equals(apT("check.resent", { n = 1 }), "1 check rattrapé auprès du serveur.", "one check")
    check(apT("trap.fuel_leak", { n = 1 }):find("cellule perdue", 1, true) ~= nil,
          "one cell lost, not '1 cellules perdues'")
    check(apT("trap.fuel_leak", { n = 4 }):find("cellules perdues", 1, true) ~= nil,
          "and 'cellules perdues' for four too")
    apLangResolve(nil)
end)

test("language: the singular holds in every language, not just French", function()
    for _, code in ipairs({ "en", "fr", "es", "de", "it", "pt" }) do
        apLangResolve(code)
        local one = apT("hud.summary.ships", { count = 1 })
        local three = apT("hud.summary.ships", { count = 3 })
        check(one ~= three:gsub("3", "1"),
              code .. ": the singular is not the plural with a different number (" .. one .. ")")
    end
    apLangResolve(nil)
end)

test("language: an integer arriving as a float still prints without a decimal point", function()
    apLangResolve("fr")
    equals(apT("hud.goal", { n = 3.0 }), "Battre le vaisseau amiral 3 fois", "not '3.0 fois'")
    equals(apT("hud.goal", { n = 1.0 }), "Battre le vaisseau amiral",
           "and the singular recognizes the float as one")
    equals(apT("trap.hull_damage", { n = 2.0 }), "Intégrité de coque : -2. Aucun impact enregistré.",
           "in an ordinary sentence too")
    apLangResolve(nil)
end)

test("language: with no quantity, or above one, the base key is used", function()
    apLangResolve("fr")
    equals(apT("check.sent", { location = "Sector 1 Clear" }), "Check validé : Sector 1 Clear",
           "no quantity: nothing changes")
    equals(apT("dash.checks.remaining", { n = 0 }), "0 restants",
           "zero stays plural, and that's written in i18n.lua")
    apLangResolve(nil)
end)

test("language: a missing singular variant doesn't break anything", function()
    apLangResolve("fr")
    equals(apT("energylink.empty", { n = 1 }), _G.apLangTables.fr["energylink.empty"],
           "the base key is rendered as-is")
    apLangResolve(nil)
end)

test("language: the YAML choice wins over the game's", function()
    sim.gameLanguage = ""
    apLangResolve("fr")
    equals(_G.apLang.code, "fr", "YAML decides")
    equals(_G.apLang.source, "yaml", "and the source says so")
    apLangResolve(nil)
end)

test("language: an unsupported language falls back to the game, then to English", function()
    sim.gameLanguage = "fr"
    apLangResolve("kl")
    equals(_G.apLang.code, "fr", "falls back to the game's language")

    sim.gameLanguage = "ja"
    apLangResolve("kl")
    equals(_G.apLang.code, "en", "then to English")
    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("language: parameters are substituted, never translated", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    local line = apT("item.received.from", { item = "20 Scrap", sender = "Nina" })
    check(line:find("20 Scrap", 1, true), "the item's name passes through untouched")
    check(line:find("Nina", 1, true), "so does the player's name")
    check(line:find("Reçu", 1, true), "but the sentence is in French")
    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("language: an unknown key is never shown raw", function()
    local shown = apT("an.id.that.does.not.exist")
    check(not shown:find("an.id.that", 1, true), "the key doesn't leak onto the screen")
    check(#shown > 0, "and something readable comes out anyway")
    check(sim.logged("UNKNOWN KEY"), "the log, though, names it")
end)

test("language: a forgotten parameter shows up instead of leaving a gap", function()
    local line = apT("item.received.from", { sender = "Nina" })
    check(line:find("{item}", 1, true), "the missing parameter stays visible")
end)

test("language: every supported language is complete and invents nothing", function()
    local english = _G.apLangTables.en
    check(english ~= nil, "English table present")

    local checked = 0
    for code, table_ in pairs(_G.apLangTables) do
        if code ~= "en" then
            checked = checked + 1
            local extra, missing = {}, {}
            for key in pairs(table_) do
                if english[key] == nil then extra[#extra + 1] = key end
            end
            for key in pairs(english) do
                if table_[key] == nil then missing[#missing + 1] = key end
            end
            equals(#extra, 0, code .. " invents no key (" .. table.concat(extra, ", ") .. ")")
            if #missing > 0 then
                log("[TEST] " .. code .. ": " .. #missing .. " untranslated key(s)")
            end
        end
    end
    check(checked >= 5, "at least five languages besides English (" .. checked .. ")")
end)

test("language: every supported language actually applies", function()
    for code in pairs(_G.apLangTables) do
        apLangResolve(code)
        equals(_G.apLang.code, code, "language " .. code .. " is accepted")
        local sample = apT("hud.close")
        check(#sample > 0, code .. " renders something readable")
    end
    apLangResolve(nil)
end)

test("language: French is complete, it's the project's reference language", function()
    local english = _G.apLangTables.en
    local french = _G.apLangTables.fr
    check(english ~= nil, "English table present")
    check(french ~= nil, "French table present")

    local extra = {}
    for key in pairs(french or {}) do
        if english[key] == nil then extra[#extra + 1] = key end
    end
    equals(#extra, 0, "no French key missing from English (" .. table.concat(extra, ", ") .. ")")

    local missing = 0
    for key in pairs(english or {}) do
        if french[key] == nil then missing = missing + 1 end
    end
    equals(missing, 0, "French is complete")
end)

test("language: each string carries the same parameters in both languages", function()
    local function placeholders(text)
        local found = {}
        for name in text:gmatch("{(%w+)}") do found[name] = true end
        return found
    end
    local wrong = {}
    for key, english in pairs(_G.apLangTables.en) do
        local french = _G.apLangTables.fr[key]
        if french ~= nil then
            local a, b = placeholders(english), placeholders(french)
            for name in pairs(a) do
                if not b[name] then wrong[#wrong + 1] = key .. " (missing {" .. name .. "})" end
            end
            for name in pairs(b) do
                if not a[name] then wrong[#wrong + 1] = key .. " ({" .. name .. "} extra)" end
            end
        end
    end
    equals(#wrong, 0, "parameters aligned (" .. table.concat(wrong, ", ") .. ")")
end)

test("language: a French player reads their run in French", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    sim.startRun(true)
    sim.clearLog()

    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    apQueueItem({ kind = "trap", eff = "fleet_advance" })
    drain()

    check(shownKey("item.received"), "the received item is announced in French")
    check(shownKey("trap.title.fleet_advance") or shownKey("trap.sprung"), "so is the trap, by its French name")
    check(shownKey("trap.fleet_advance"), "and its description")
    check(not sim.shown("Received "), "no leftover English")
    check(not sim.shown("Trap:"), "not for traps either")

    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("a trap this mod doesn't know says so, instead of doing nothing", function()
    sim.startRun(true)
    sim.clearLog()
    apQueueItem({ kind = "trap", eff = "a_future_effect", display = "Reactor Meltdown" })
    drain()

    check(shownKey("item.unknown", { name = "Reactor Meltdown" }),
        "the player reads the Archipelago name of what just arrived")
    check(not sim.shown("a_future_effect"), "and not the technical id")
    check(sim.logged("unknown trap: a_future_effect"), "that the log, though, keeps")
end)

test("boarding trap: an intruder comes aboard, on the enemy side", function()
    sim.startRun(true)
    local before = sim.player.vCrewList:size()

    apQueueItem({ kind = "trap", eff = "boarding" })
    drain()

    equals(sim.player.vCrewList:size(), before + 1, "someone came aboard")
    local last = sim.player.vCrewList[sim.player.vCrewList:size() - 1]
    check(last.intruder == true, "and it is HOSTILE, not a recruit")
    equals(last.iShipId, 1, "it belongs to the enemy ship, so it doesn't count for us")
    check(last.iRoomId ~= nil, "it appears in a room of the ship")
    local system = nil
    for i = 0, sim.player.vSystemList:size() - 1 do
        local candidate = sim.player.vSystemList[i]
        if candidate.roomId == last.iRoomId then system = apSystemLabel(candidate.iSystemType) end
    end
    if system then
        check(shownKey("trap.boarding.system", { system = system }), "and the player sees it arrive, by the room's system")
    else
        check(shownKey("trap.boarding.aboard"), "and the player sees it arrive")
    end
    check(not sim.shown("room " .. tostring(last.iRoomId)), "no room number the player cannot place")
    check(sim.logged("trap triggered: trap.boarding"), "the log names the effect, not the item")
end)

test("anti-ship battery trap: armed at a quiet beacon, sprung in the next fight", function()
    sim.startRun(true)
    sim.loadedEvents = {}
    apQueueItem({ kind = "trap", eff = "asb" })
    drain()
    equals(apTrapAsbArmed(), 1, "the battery waits for a fight")
    check(shownKey("trap.asb"), "and the player is warned")
    sim.tick(120)
    equals(#sim.loadedEvents, 0, "no fight, no battery")

    sim.enemy = sim.makeShip(1)
    sim.starMap.bossLevel = true
    sim.tick(120)
    equals(#sim.loadedEvents, 0, "never in the Last Stand")
    sim.starMap.bossLevel = false
    sim.space.bPDS = true
    sim.tick(120)
    equals(#sim.loadedEvents, 0, "a beacon that already has a battery keeps the trap for later")
    sim.space.bPDS = false
    sim.tick(120)
    equals(sim.loadedEvents[1], "AP_TRAP_ASB", "the battery joins the fight")
    equals(#sim.loadedEvents, 1, "once")
    equals(apTrapAsbArmed(), 0, "and the trap is spent")
    sim.enemy = nil
end)

test("anti-ship battery trap: at most two wait at once", function()
    sim.startRun(true)
    for _ = 1, 3 do
        apQueueItem({ kind = "trap", eff = "asb" })
    end
    drain()
    equals(apTrapAsbArmed(), 2, "two batteries wait")
    check(sim.logged("trap asb impossible (floor reached), falling back to"), "the third becomes a gentler trap")
end)

test("power surge trap: waits for a fight, one fight trap per fight", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    apQueueItem({ kind = "trap", eff = "power_surge" })
    apQueueItem({ kind = "trap", eff = "asb" })
    drain()
    equals(apFightTrapArmed("power_surge"), 1, "the surge waits for a fight")
    check(shownKey("trap.power_surge"), "and the player is warned")

    sim.enemy = sim.makeShip(1)
    sim.tick(240)
    equals(#sim.loadedEvents, 1, "one trap per fight")
    equals(sim.loadedEvents[1], "AP_TRAP_ASB", "the battery first")
    sim.jumpArrive()
    sim.tick(120)
    local event = sim.loadedEvents[2]
    check(event == "AP_TRAP_SURGE_LASER_LIGHT" or event == "AP_TRAP_SURGE_DRONES_LIGHT",
        "the next fight gets the surge, a light one in sector 1 (" .. tostring(event) .. ")")
    equals(apFightTrapArmed("power_surge"), 0, "and the trap is spent")
    check(shownKey("trap.named", { name = apT("trap.title.power_surge"), effect = apT("trap.power_surge") }),
        "the trap is named in the player's language")

    apQueueItem({ kind = "trap", eff = "power_surge" })
    sim.enemy = nil
    sim.jumpArrive()
    drain()
    sim.starMap.worldLevel = 4
    sim.enemy = sim.makeShip(1)
    sim.jumpArrive()
    sim.tick(120)
    event = sim.loadedEvents[3]
    check(event == "AP_TRAP_SURGE_LASER" or event == "AP_TRAP_SURGE_DRONES",
        "from sector 3, the Flagship's own surge (" .. tostring(event) .. ")")
    sim.starMap.worldLevel = 0
    sim.enemy = nil
end)

local function seconds(n)
    sim.tick(math.floor(n * 60))
end

local function controlledCrew(ship)
    local found = {}
    for i = 0, ship.vCrewList:size() - 1 do
        if ship.vCrewList[i].bMindControlled then found[#found + 1] = ship.vCrewList[i] end
    end
    return found
end

local function hackedSystems(ship)
    local found = {}
    for i = 0, ship.vSystemList:size() - 1 do
        local system = ship.vSystemList[i]
        if system.iHackEffect >= 2 and system.bUnderAttack then found[#found + 1] = system end
    end
    return found
end

test("super shield trap: the next enemy with shields gets a Zoltan shield, lighter early on", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    apQueueItem({ kind = "trap", eff = "super_shield" })
    drain()
    equals(apFightTrapArmed("super_shield"), 1, "the shield waits for a fight")
    check(shownKey("trap.super_shield"), "and the player is warned")

    sim.enemy = sim.makeShip(1)
    sim.tick(120)
    equals(#sim.loadedEvents, 0, "an enemy with no shield system keeps the trap for later")
    sim.enemy._systemsHeld = { [0] = true }
    sim.tick(120)
    equals(sim.loadedEvents[1], "AP_TRAP_SUPER_SHIELD_LIGHT", "a light one in sector 1")
    equals(apFightTrapArmed("super_shield"), 0, "and the trap is spent")

    apQueueItem({ kind = "trap", eff = "super_shield" })
    sim.enemy = nil
    sim.jumpArrive()
    drain()
    sim.starMap.worldLevel = 4
    sim.enemy = sim.makeShip(1)
    sim.enemy._systemsHeld = { [0] = true }
    sim.jumpArrive()
    sim.tick(120)
    equals(sim.loadedEvents[2], "AP_TRAP_SUPER_SHIELD", "the full one from sector 3")
    sim.starMap.worldLevel = 0
    sim.enemy = nil
end)

test("mind control trap: one crew member is taken for 15 seconds of play, never the last one", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    apQueueItem({ kind = "trap", eff = "mind_control" })
    drain()
    equals(apFightTrapArmed("mind_control"), 1, "the trap waits for a fight")
    check(shownKey("trap.mind_control"), "and the player is warned")

    -- A lone crew member able to answer (the others are a slug and dead): nobody is taken, the trap waits.
    local crew = sim.player.vCrewList
    crew[1].species = "slug"
    crew[2].bDead = true
    sim.enemy = sim.makeShip(1)
    sim.tick(120)
    equals(#sim.loadedEvents, 0, "never the last one who could answer")
    equals(#controlledCrew(sim.player), 0, "nobody taken")
    equals(apFightTrapArmed("mind_control"), 1, "the trap still waits")

    crew[2].bDead = false
    sim.tick(120)
    equals(sim.loadedEvents[1], "AP_TRAP_MIND_CONTROL", "the player is told")
    local taken = controlledCrew(sim.player)
    equals(#taken, 1, "one crew member is taken")
    check(taken[1].species ~= "slug", "never a telepath")
    equals(apFightTrapArmed("mind_control"), 0, "and the trap is spent")

    Hyperspace.App.gui.bPaused = true
    seconds(30)
    equals(#controlledCrew(sim.player), 1, "a pause stops the clock")
    Hyperspace.App.gui.bPaused = false
    -- bAutoPaused stays up after an event box closes while the game runs: it must not stop the clock.
    Hyperspace.App.gui.bAutoPaused = true
    -- Up to 2 seconds went by between the spring and the pause.
    seconds(11)
    equals(#controlledCrew(sim.player), 1, "still taken after 11 to 13 seconds")
    seconds(4)
    equals(#controlledCrew(sim.player), 0, "given back after 15")
    Hyperspace.App.gui.bAutoPaused = nil
    check(sim.logged("enemy mind_control over: time is up"), "the log says why")
    sim.enemy = nil
end)

test("mind control trap: given back when the fight ends, at a jump and after loading a save", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    for _ = 1, 2 do
        apQueueItem({ kind = "trap", eff = "mind_control" })
    end
    drain()
    sim.enemy = sim.makeShip(1)
    sim.tick(120)
    equals(#controlledCrew(sim.player), 1, "taken")
    sim.enemy._targetable.hostile = false
    sim.tick(1)
    equals(#controlledCrew(sim.player), 0, "a surrender gives them back")

    sim.enemy = sim.makeShip(1)
    sim.jumpArrive()
    sim.tick(120)
    equals(#controlledCrew(sim.player), 1, "taken again in the next fight")
    sim.startRun(false)
    sim.tick(1)
    equals(#controlledCrew(sim.player), 0, "a save loaded in the middle gives them back")
    equals(Hyperspace.playerVariables.ap_trap_power_active, 0, "and the mark is gone")
    sim.enemy = nil
end)

test("hacking trap: one powered system is hacked for 8 seconds, ends with the fight or the jump", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    for _ = 1, 2 do
        apQueueItem({ kind = "trap", eff = "hacking" })
    end
    drain()
    equals(apFightTrapArmed("hacking"), 2, "both wait for a fight")
    check(shownKey("trap.hacking"), "and the player is warned")

    sim.enemy = sim.makeShip(1)
    sim.tick(120)
    equals(sim.loadedEvents[1], "AP_TRAP_HACKING", "the player is told")
    local hacked = hackedSystems(sim.player)
    equals(#hacked, 1, "one system is hacked")
    local name = hacked[1].name
    check(name == "shields" or name == "engines" or name == "weapons" or name == "drones",
        "a system the enemy would hack (" .. tostring(name) .. ")")
    hacked[1].iHackEffect = 0
    sim.tick(1)
    equals(#hackedSystems(sim.player), 1, "held while it lasts")
    seconds(8)
    equals(#hackedSystems(sim.player), 0, "free after 8 seconds")
    equals(#sim.loadedEvents, 1, "one trap per fight")

    sim.jumpArrive()
    sim.tick(120)
    equals(#hackedSystems(sim.player), 1, "the second one in the next fight")
    sim.jumpArrive()
    equals(#hackedSystems(sim.player), 0, "a jump ends it")
    sim.enemy = nil
end)

test("anti-ship battery trap: the battery stops once the enemy gives up", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    sim.space.bPDS = false
    apQueueItem({ kind = "trap", eff = "asb" })
    drain()
    sim.enemy = sim.makeShip(1)
    sim.tick(120)
    equals(sim.loadedEvents[1], "AP_TRAP_ASB", "the battery joins the fight")
    sim.tick(120)
    equals(#sim.loadedEvents, 1, "and keeps firing while the enemy fights")
    sim.enemy._targetable.hostile = false
    sim.tick(120)
    equals(sim.loadedEvents[2], "AP_TRAP_ASB_END", "a surrender switches it off")
    sim.tick(120)
    equals(#sim.loadedEvents, 2, "once")
    sim.enemy = nil
end)

test("anti-ship battery trap: on an asteroid field, the asteroids stay once the battery stops", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    sim.space.asteroidGenerator.bRunning = true
    apQueueItem({ kind = "trap", eff = "asb" })
    drain()
    sim.enemy = sim.makeShip(1)
    sim.tick(120)
    equals(sim.loadedEvents[1], "AP_TRAP_ASB", "the battery joins the fight")
    sim.enemy.bDestroyed = true
    sim.tick(120)
    equals(sim.loadedEvents[2], "AP_TRAP_ASB_END", "the battery stops with the fight")
    equals(sim.loadedEvents[3], "AP_TRAP_RESTORE_ASTEROID", "and the beacon gets its asteroids back")
    equals(#sim.loadedEvents, 3, "nothing else")
    sim.space.asteroidGenerator.bRunning = false
    sim.enemy = nil
end)

test("hazard trap: the next fight's beacon gets a hazard it lacked, gone once the fight is over", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.loadedEvents = {}
    sim.space.bNebula = false
    sim.space.asteroidGenerator.bRunning = true
    apQueueItem({ kind = "trap", eff = "hazard" })
    drain()
    equals(apFightTrapArmed("hazard"), 1, "the hazard waits for a fight")
    check(shownKey("trap.named", { name = apT("trap.title.hazard"), effect = apT("trap.hazard") }),
        "and the player is warned, in their language")
    sim.enemy = sim.makeShip(1)
    sim.tick(120)
    local event = sim.loadedEvents[1]
    check(event ~= nil and event:find("^AP_TRAP_HAZARD_") ~= nil, "a hazard joins the fight (" .. tostring(event) .. ")")
    check(event ~= "AP_TRAP_HAZARD_ASTEROID", "never one the beacon already has")
    sim.enemy._targetable.hostile = false
    sim.tick(120)
    local nebula = event == "AP_TRAP_HAZARD_NEBULA" or event == "AP_TRAP_HAZARD_STORM"
    equals(sim.loadedEvents[2], nebula and "AP_TRAP_HAZARD_END_NEBULA" or "AP_TRAP_HAZARD_END",
        "the hazard clears with the fight")
    equals(sim.loadedEvents[3], "AP_TRAP_RESTORE_ASTEROID", "and the beacon keeps its own asteroids")
    sim.space.asteroidGenerator.bRunning = false
    sim.enemy = nil
end)

test("hazard trap: a nebula brought by the trap is removed, the beacon's own nebula stays", function()
    for _, hadNebula in ipairs({ false, true }) do
        sim.startRun(true)
        sim.jumpArrive()
        sim.loadedEvents = {}
        sim.space.bNebula = hadNebula
        sim.space.bStorm = true
        sim.space.asteroidGenerator.bRunning = true
        sim.space.sunLevel = true
        sim.space.pulsarLevel = not hadNebula
        apQueueItem({ kind = "trap", eff = "hazard" })
        drain()
        sim.enemy = sim.makeShip(1)
        sim.tick(120)
        if hadNebula then
            equals(#sim.loadedEvents, 1, "a beacon in a nebula: the pulsar is all that is left")
            equals(sim.loadedEvents[1], "AP_TRAP_HAZARD_PULSAR", "")
        else
            equals(sim.loadedEvents[1], "AP_TRAP_HAZARD_NEBULA", "the only hazard this beacon lacks")
            sim.enemy.bDestroyed = true
            sim.tick(120)
            equals(sim.loadedEvents[2], "AP_TRAP_HAZARD_END_NEBULA", "the trap's nebula goes away")
        end
        sim.space.bStorm, sim.space.sunLevel, sim.space.pulsarLevel = false, false, false
        sim.space.asteroidGenerator.bRunning = false
        sim.space.bNebula = false
        sim.enemy = nil
    end
end)

test("a head start is announced with the system's name in the player's language", function()
    sim.startRun(true)
    sim.clearLog()
    apQueueItem({ kind = "start", sys = "engines", n = 1, display = "Head Start: Engines" })
    drain()
    check(shownKey("start.received", { item = apSystemLabel("engines") }), "the game's name of the system")
end)

test("boarding trap: refused when only one crew member is left", function()
    sim.startRun(true)
    for i = 1, sim.player.vCrewList:size() - 1 do
        sim.player.vCrewList[i].bDead = true
    end
    local before = sim.player.vCrewList:size()

    apQueueItem({ kind = "trap", eff = "boarding" })
    drain()

    equals(sim.player.vCrewList:size(), before, "no one comes aboard")
    check(sim.logged("trap boarding impossible (floor reached), falling back to"),
        "it falls back to a gentler effect, and the log says which")
end)

test("DeathLink: boarding is a receivable effect, with the same floor", function()
    apDeathLinkConfigure({ enabled = true, effect = "boarding" })
    sim.startRun(true)
    local before = sim.player.vCrewList:size()

    apDeathLinkReceive("Nina", "died")

    equals(sim.player.vCrewList:size(), before + 1, "an intruder came aboard")
    check(shownKey("deathlink.effect.boarding"), "and the received death is announced as such")
end)

test("an item whose delivery raises an error says so, instead of vanishing", function()
    sim.startRun(true)
    local restore = stub("apDeliverEquipment", function() error("the engine blew up") end)
    sim.clearLog()

    apQueueItem({ kind = "weapon", bp = "LASER_BURST_2", display = "Burst Laser Mark II" })
    drain()

    check(shownKey("item.failed", { name = "Burst Laser Mark II" }),
        "the player reads the Archipelago name of what didn't arrive")
    check(sim.logged("delivery failed"), "and the log carries the cause")
    restore()
end)

test("language: the dashboard follows the language", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    sim.startRun(true)
    sim.renderGui()
    apToggleHud()
    sim.renderGui()

    check(sim.drawnText("VAISSEAUX"), "headers are translated")
    check(sim.drawnText("FERMER"), "so is the close button")
    check(not sim.drawnText("TAB or Esc"), "no leftover English")

    apToggleHud()
    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("language: the Archipelago shop speaks the player's language", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    sim.startRun(true)
    apApplyShopGifts()

    local deal = sim.rarityFor("AP_DEAL_1", 0)
    check(deal.title.data:find("Pacte", 1, true), "the deal is announced in French")
    check(deal.description.data:find("ferraille", 1, true),
          "and the running text uses the French word")
    check(apT("filler.scrap", { n = 20 }):find("ferraille", 1, true),
          "and so does the item label, like in the other five languages")

    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("language: an Archipelago item's name is never translated", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    sim.startRun(true)
    sim.clearLog()

    apQueueItem({ kind = "filler", res = "scrap", n = 20,
                  display = "20 Scrap", sender = "Berserker" })
    drain()
    check(sim.shown("20 Scrap"), "the Archipelago name passes through untouched")
    check(sim.shown("Berserker"), "so does the player's name")

    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("language: the seed picks the language as soon as it's received", function()
    sim.gameLanguage = ""
    apLangResolve(nil)
    applySeed({
        contract = CONTRACT, language = "fr",
        kinds = { "filler" }, kinds_required = {},
        items = {}, loc = {},
    })
    equals(_G.apLang.code, "fr", "the seed forces its language")
    equals(_G.apLang.source, "yaml", "and the mod knows where it came from")

    apLangResolve(nil)
end)

test("language: a seed with no choice lets the game decide", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    applySeed({
        contract = CONTRACT,
        kinds = { "filler" }, kinds_required = {},
        items = {}, loc = {},
    })
    equals(_G.apLang.code, "fr", "follows FTL")
    equals(_G.apLang.source, "jeu", "and the mod says so")

    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("an item received outside a run waits, it isn't lost", function()
    sim.started = false
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    apDeliverPending()
    equals(sim.player.currentScrap, 0, "nothing is delivered outside a run")

    sim.startRun(true)
    sim.jumpArrive()
    equals(sim.player.currentScrap, 20, "the waiting item is delivered on the first jump")
end)

test("nothing is delivered during combat", function()
    sim.startRun(true)
    sim.enemy = sim.makeShip(1)
    apQueueItem({ kind = "filler", res = "scrap", n = 50 })
    sim.jumpArrive()
    equals(sim.player.currentScrap, 0, "combat in progress: delivery postponed")

    sim.enemy = nil
    sim.jumpArrive()
    equals(sim.player.currentScrap, 50, "combat over: the item arrives")
end)

test("a neutral ship at the beacon does not hold deliveries back, a hostile one does", function()
    sim.startRun(true)
    sim.enemy = sim.makeShip(1)
    sim.enemy._targetable.hostile = false
    apQueueItem({ kind = "filler", res = "scrap", n = 50 })
    sim.tick(240)
    equals(sim.player.currentScrap, 50, "a guard or a trader waiting at the beacon is not a fight")

    sim.enemy._targetable.hostile = true
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    sim.tick(240)
    equals(sim.player.currentScrap, 50, "once it turns hostile, the next item waits")
    sim.enemy = nil
end)

test("all six of the apworld's resources are applied", function()
    sim.startRun(true)
    local before = { fuel = sim.player.fuel_count, missiles = sim.player._missiles,
                     parts = sim.player._droneParts, crew = crewCount() }
    sim.player.ship.hullIntegrity.first = 20

    for _, descriptor in ipairs({
        { kind = "filler", res = "scrap", n = 20 },
        { kind = "filler", res = "fuel", n = 5 },
        { kind = "filler", res = "missiles", n = 3 },
        { kind = "filler", res = "drone_parts", n = 2 },
        { kind = "filler", res = "hull", n = 5 },
        { kind = "filler", res = "crew", n = 1 },
    }) do
        apQueueItem(descriptor)
    end
    drain()

    equals(sim.player.currentScrap, 20, "scrap")
    equals(sim.player.fuel_count, before.fuel + 5, "fuel")
    equals(sim.player._missiles, before.missiles + 3, "missiles")
    equals(sim.player._droneParts, before.parts + 2, "drone_parts")
    equals(sim.player.ship.hullIntegrity.first, 25, "hull")
    equals(crewCount(), before.crew + 1, "crew - the resource the mod used to ignore")
end)

test("a crew member received while the crew is full stays queued", function()
    sim.startRun(true)
    sim.player._crewCap = 3
    apQueueItem({ kind = "filler", res = "crew", n = 1 })
    drain()
    equals(crewCount(), 3, "the crew member isn't delivered")
    check(sim.logged("delivery deferred"), "and the mod says so in the log")

    sim.player.vCrewList[0].bDead = true
    drain()
    equals(crewCount(), 3, "the item set aside is indeed delivered later")
end)

test("all five of the apworld's traps are applied", function()
    sim.startRun(true)
    sim.player.ship.hullIntegrity.first = 30

    apQueueItem({ kind = "trap", eff = "fire" })
    apQueueItem({ kind = "trap", eff = "breach" })
    apQueueItem({ kind = "trap", eff = "fuel_leak" })
    apQueueItem({ kind = "trap", eff = "system_damage" })
    apQueueItem({ kind = "trap", eff = "fleet_advance" })
    drain()
    check(#sim.player._fires > 0, "fire: a fire started")
    check(sim.player._breaches == 0, "a burst springs one trap, then waits (release, collect)")
    for _ = 1, 5 do
        sim.tick(600)
        drain()
    end

    check(sim.player._breaches > 0, "breach: a breach opened")
    check(#sim.player._breachRooms > 0, "the game's own breach, in a room: a hit with no damage opens none")
    local told = false
    for _, name in ipairs(sim.loadedEvents or {}) do
        if name == "AP_TRAP_BREACH" then told = true end
    end
    check(told, "and a message box tells the player, like the power surge")
    check(sim.player.fuel_count < 16, "fuel_leak: fuel disappeared")
    check(sim.logged("trap.system_damage"), "system_damage: a system was hit")
    equals(sim.pursuit, 1, "fleet_advance: the rebel fleet advanced")
end)

test("an unknown kind doesn't break anything", function()
    sim.startRun(true)
    apQueueItem({ kind = "a_future_kind", bp = "X" })
    drain()
    equals(sim.errors, 0, "no error reported to the engine")
end)

test("a sent check is visible on screen", function()
    sim.startRun(true)
    applySeed({ loc = { ["a:1"] = "Kestrel Cruiser A: Reach sector 3" } })
    sim.clearLog()
    apSendCheck("a:1", "a sector")
    apNotifyFlushForTesting()
    check(sim.shown("Kestrel Cruiser A: Reach sector 3"),
          "the player sees the Archipelago name of the location")
end)

test("many checks at once are summarized, they don't flood the screen", function()
    sim.startRun(true)
    applySeed({ loc = {
        ["m:1"] = "Location 1", ["m:2"] = "Location 2", ["m:3"] = "Location 3",
        ["m:4"] = "Location 4", ["m:5"] = "Location 5", ["m:6"] = "Location 6",
    } })
    sim.clearLog()
    for index = 1, 6 do
        apSendCheck("m:" .. index, "batch")
    end
    apNotifyFlushForTesting()

    local lines = 0
    for _, line in ipairs(sim.screen) do
        if line:find("check", 1, true) or line:find("Check", 1, true) then lines = lines + 1 end
    end
    equals(lines, 1, "a single line for all six")
    check(sim.shown("6"), "and it gives the count")
end)

test("three checks or fewer keep their name", function()
    sim.startRun(true)
    applySeed({ loc = { ["p:1"] = "Location A", ["p:2"] = "Location B" } })
    sim.clearLog()
    apSendCheck("p:1", "one")
    apSendCheck("p:2", "two")
    apNotifyFlushForTesting()
    check(sim.shown("Location A"), "the first one is named")
    check(sim.shown("Location B"), "so is the second")
end)

test("a check outside the seed is still announced, with what is known", function()
    sim.startRun(true)
    applySeed({})
    sim.clearLog()
    apSendCheck("unknown:1", "an achievement")
    apNotifyFlushForTesting()
    check(sim.shown("an achievement") or sim.shown("unknown:1"), "something is shown")
end)

test("offline, a sent check doesn't raise any error", function()
    sim.startRun(true)
    check(type(_G.apNetSendCheck) == "function", "the network module is indeed loaded")
    apSendCheck("PLAYER_SHIP_HARD:sector:3", "a sector")
    sim.tick(2)
    equals(sim.errors, 0, "no error reported to the engine")
    equals(apLocationNameFor("something:else"), nil, "and the lookup cleanly returns nil")
end)

test("the kinds announced to the contract are the ones the mod can actually handle", function()
    for _, kind in ipairs({ "ship", "cap", "start", "filler", "trap", "weapon", "drone", "augment" }) do
        check(_G.apSupportedKinds[kind] == true, "kind announced: " .. kind)
    end
end)

local function scrapCalls()
    return sim.player._scrapCalls
end

local function everyCreditIsAGift()
    for _, call in ipairs(scrapCalls()) do
        if call.n > 0 and call.income ~= false then
            return false, tostring(call.n) .. " credited with income=" .. tostring(call.income)
        end
    end
    return true, ""
end

test("scrap: a gift arrives whole", function()
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    drain()
    equals(sim.player.currentScrap, 20, "20 asked, 20 received")
    equals(#scrapCalls(), 1, "a single call to the engine")
end)

test("scrap: a gift is never combat income", function()
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 50 })
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    drain()
    local ok, why = everyCreditIsAGift()
    check(ok, "every credit is a gift: " .. why)
end)

test("scrap: gifts add up, they don't replace each other", function()
    sim.startRun(true)
    for _ = 1, 4 do
        apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    end
    apQueueItem({ kind = "filler", res = "scrap", n = 50 })
    drain()
    equals(sim.player.currentScrap, 130, "4 x 20 + 50")
end)

test("scrap: the amount comes from the descriptor, not a hardcoded value", function()
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 137 })
    drain()
    equals(sim.player.currentScrap, 137, "137 asked, 137 received")
end)

test("scrap: a gift of zero credits nothing and breaks nothing", function()
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 0 })
    drain()
    equals(sim.player.currentScrap, 0, "balance unchanged")
    equals(sim.errors, 0, "no error reported to the engine")
end)

test("scrap: the queue keeps the exact amount during combat", function()
    sim.startRun(true)
    sim.enemy = sim.makeShip(1)
    apQueueItem({ kind = "filler", res = "scrap", n = 50 })
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    drain()
    equals(sim.player.currentScrap, 0, "combat: nothing goes through")
    equals(#scrapCalls(), 0, "and the engine isn't even called")

    sim.enemy = nil
    drain()
    equals(sim.player.currentScrap, 70, "combat over: both gifts arrive, whole")
end)

test("scrap: the player is told what they just received", function()
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    drain()
    check(sim.shown("20 Scrap") or sim.shown("20 scrap"),
          "the on-screen message names the amount")
end)

test("scrap: Archipelago's name wins over our own label", function()
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap", sender = "Nina" })
    drain()
    check(sim.shown("Nina"), "the sender is named")
end)

test("scrap: no module drops the balance below zero", function()
    sim.startRun(true)
    sim.setStore(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    drain()

    sim.player.currentScrap = 0
    if _G.apEnergyLinkContribute then pcall(_G.apEnergyLinkContribute) end
    drain(2)
    sim.tick(200)
    check(not sim.player._scrapWentNegative, "the balance never went below zero")
end)

test("scrap: EnergyLink only deposits what is above the threshold", function()
    if _G.apEnergyLink == nil or _G.apEnergyLinkContribute == nil then
        check(true, "EnergyLink absent from this build: nothing to check")
        return
    end
    sim.startRun(true)
    _G.apEnergyLink.enabled = true
    _G.apEnergyLink.depositScrapAbove = 100
    _G.apEnergyLink.depositScrapShare = 0.25
    sim.player.currentScrap = 200
    local sent = 0
    local restore = stub("apNetEnergyLinkDeposit", function(joules) sent = sent + joules end)
    pcall(_G.apEnergyLinkContribute)
    restore()

    equals(sim.player.currentScrap, 175, "25% of the 100 surplus, not a cent more")
    check(not sim.player._scrapWentNegative, "and never below zero")
    _G.apEnergyLink.depositScrapAbove = 0
end)

test("EnergyLink: the deposit message says what lands in the reserve once the loss is taken", function()
    if _G.apEnergyLink == nil or _G.apEnergyLinkContribute == nil then
        check(true, "EnergyLink absent from this build: nothing to check")
        return
    end
    sim.startRun(true)
    _G.apEnergyLink.enabled = true
    _G.apEnergyLink.depositScrapAbove = 0
    local above = _G.apEnergyLink.depositFuelAbove
    sim.player.fuel_count = above + 12
    sim.clearLog()
    local restore = stub("apNetEnergyLinkDeposit", function() return true end)
    pcall(_G.apEnergyLinkContribute)
    restore()
    check(sim.shown(apT("energylink.sent", { what = apT("energylink.part.fuel", { n = 12 }), net = "9" })),
        "12 fuel given, 9 in the reserve: the dashboard's figure grows by 9")
    sim.player.fuel_count = above + 2
    sim.clearLog()
    restore = stub("apNetEnergyLinkDeposit", function() return true end)
    pcall(_G.apEnergyLinkContribute)
    restore()
    check(sim.shown(apT("energylink.sent", { what = apT("energylink.part.fuel", { n = 2 }), net = "1.5" })),
        "2 fuel given, 1.5 in the reserve")
    apLangResolve("fr")
    sim.player.fuel_count = above + 2
    sim.clearLog()
    restore = stub("apNetEnergyLinkDeposit", function() return true end)
    pcall(_G.apEnergyLinkContribute)
    restore()
    check(sim.shown(apT("energylink.sent", { what = apT("energylink.part.fuel", { n = 2 }), net = "1,5" })),
        "in French the decimal is a comma (Windows, 11/11)")
    apLangResolve(nil)
end)

test("scrap: below the threshold, EnergyLink takes nothing", function()
    if _G.apEnergyLink == nil or _G.apEnergyLinkContribute == nil then
        check(true, "EnergyLink absent from this build: nothing to check")
        return
    end
    sim.startRun(true)
    _G.apEnergyLink.enabled = true
    _G.apEnergyLink.depositScrapAbove = 100
    _G.apEnergyLink.depositScrapShare = 0.25
    sim.player.currentScrap = 40
    local restore = stub("apNetEnergyLinkDeposit", function() end)
    pcall(_G.apEnergyLinkContribute)
    restore()

    equals(sim.player.currentScrap, 40, "nothing is taken below the threshold")
    _G.apEnergyLink.depositScrapAbove = 0
end)

test("inventory: a ship key really unlocks the ship", function()
    sim.startRun(true)
    local before = #_G.apInventory.ships
    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_TESTE", display = "Test Cruiser Key" })
    drain()
    equals(#_G.apInventory.ships, before + 1, "the ship enters the inventory")
    check(sim.unlocked["PLAYER_SHIP_TESTE"] == true, "and it's unlocked on the game's side")
    check(sim.shown("Test Cruiser Key"), "the player sees what they received")
end)

test("inventory: receiving the same ship twice only counts once", function()
    sim.startRun(true)
    local before = #_G.apInventory.ships
    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_TESTE", display = "Test Cruiser Key" })
    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_TESTE", display = "Test Cruiser Key" })
    drain()
    equals(#_G.apInventory.ships, before + 1, "a single addition")
end)

test("inventory: a system cap accumulates and applies", function()
    sim.startRun(true)
    local before = _G.apSystemCap("shields")
    apQueueItem({ kind = "cap", sys = "shields", n = 1, display = "Progressive Shields" })
    apQueueItem({ kind = "cap", sys = "shields", n = 1, display = "Progressive Shields" })
    drain()
    equals(_G.apInventory.systemCaps.shields, before + 2, "both copies count")
    check(_G.apSystemCap("shields") >= before + 2,
          "the applied cap follows (" .. tostring(_G.apSystemCap("shields")) .. ")")
    check(sim.shown("Progressive Shields"), "and the player sees them arrive")
end)

test("on startup, a single line summarizes the starting bonuses", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    apQueueItem({ kind = "start", sys = "engines", n = 2, display = "Engines Head Start" })
    apQueueItem({ kind = "start", sys = "reactor", n = 1, display = "Reactor Power" })
    drain()

    sim.clearLog()
    sim.startRun(true)

    check(shownKey("start.summary"), "the player reads what they start with")
    check(sim.shown("+2"), "with the number of levels granted")
end)

test("inventory: a starting bonus accumulates for the next run", function()
    sim.startRun(true)
    local before = _G.apInventory.startingUpgrades.engines or 0
    sim.clearLog()
    apQueueItem({ kind = "start", sys = "engines", n = 2, display = "Engines Head Start" })
    drain()
    equals(_G.apInventory.startingUpgrades.engines, before + 2, "the bonus is recorded")
    check(shownKey("start.received"),
        "and it's announced as a starting bonus, not as an item received from someone")
    check(not shownKey("item.received.from"),
        "otherwise the player thinks they can use it right away")
end)

test("inventory: an incomplete descriptor is refused, not swallowed", function()
    sim.startRun(true)
    local before = #_G.apInventory.ships
    apQueueItem({ kind = "ship", display = "Key without a blueprint" })
    apQueueItem({ kind = "cap", n = 1, display = "Cap without a system" })
    drain()
    equals(#_G.apInventory.ships, before, "nothing was added")
    check(sim.logged("without a blueprint") or sim.logged("without a system"), "and the log says so")
    equals(sim.errors, 0, "without reporting anything to the engine")
end)

test("inventory: the dashboard sees new ships arrive", function()
    sim.startRun(true)
    applySeed({})
    local function summaryLine()
        for _, line in ipairs(sim.drawn) do
            if line:find("ship", 1, true) then return line end
        end
        return nil
    end
    sim.renderMenu()
    local before = summaryLine()
    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_TESTE2", display = "Test Cruiser Key" })
    drain()
    sim.renderMenu()
    check(summaryLine() ~= before,
          "the menu summary changed after the ship was received (" .. tostring(before)
          .. " -> " .. tostring(sim.drawn[1]) .. ")")
end)

test("equipment: an impossible delivery is requeued, not lost", function()
    sim.startRun(true)
    local saved = Hyperspace.App.gui.equipScreen
    Hyperspace.App.gui.equipScreen = nil

    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark II" })
    drain()
    equals(#_G.apFillerPendingForTesting(), 1, "the item waits its turn")
    check(sim.logged("delivery deferred"), "and the log says why")

    Hyperspace.App.gui.equipScreen = saved
    drain()
    equals(#_G.apFillerPendingForTesting(), 0, "the item is delivered as soon as possible")
    check(sim.shown("Burst Laser Mark II"), "and the player sees it arrive")
end)

test("inventory: the three kinds announced to the contract are truly deliverable", function()
    sim.startRun(true)
    local descriptors = {
        { kind = "ship", bp = "PLAYER_SHIP_TESTE3" },
        { kind = "cap", sys = "oxygen", n = 1 },
        { kind = "start", sys = "reactor", n = 1 },
        { kind = "filler", res = "scrap", n = 5 },
        { kind = "trap", eff = "fire" },
        { kind = "weapon", bp = "LASER_BURST_3" },
        { kind = "drone", bp = "DEFENSE_1" },
        { kind = "augment", bp = "SCRAP_COLLECTOR" },
    }
    for _, descriptor in ipairs(descriptors) do
        check(_G.apSupportedKinds[descriptor.kind] == true,
              descriptor.kind .. " is announced to the contract")
        sim.clearLog()
        apFillerResetForTesting()
        apQueueItem(descriptor)
        drain()
        check(sim.logged("item(s) delivered"),
              descriptor.kind .. " is actually delivered, not just accepted")
        equals(#_G.apFillerPendingForTesting(), 0,
               descriptor.kind .. " doesn't stay queued")
    end
end)

local function springTrapNow(effect)
    apQueueItem({ kind = "trap", eff = effect })
    drain()
end

test("trap: hull never drops below the floor", function()
    sim.startRun(true)
    for _, start in ipairs({ 1, 2, 3, 4, 10 }) do
        sim.player.ship.hullIntegrity.first = start
        sim.player.bDestroyed = false
        springTrapNow("hull_damage")
        check(sim.player.ship.hullIntegrity.first >= math.min(start, _G.apTrapLimits.hullFloor),
              "hull " .. start .. " -> " .. sim.player.ship.hullIntegrity.first)
        check(not sim.player.bDestroyed, "ship alive, started from " .. start)
    end
end)

test("trap: a ship at one hull point is not finished off", function()
    sim.startRun(true)
    sim.player.ship.hullIntegrity.first = 1
    springTrapNow("hull_damage")
    equals(sim.player.ship.hullIntegrity.first, 1, "the hull hasn't moved")
    check(not sim.player.bDestroyed, "and the ship is alive")
    check(#sim.player._fires > 0 or sim.player._breaches > 0 or sim.logged("trap triggered"),
          "a gentler fallback was applied")
end)

test("trap: the fuel leak leaves enough to jump", function()
    sim.startRun(true)
    for _, start in ipairs({ 0, 1, 2, 3, 8, 20 }) do
        sim.player.fuel_count = start
        springTrapNow("fuel_leak")
        check(sim.player.fuel_count >= math.min(start, _G.apTrapLimits.fuelFloor),
              "fuel " .. start .. " -> " .. sim.player.fuel_count)
    end
end)

test("O2 drain trap: waits for a quiet beacon, then every room loses its air once", function()
    sim.startRun(true)
    local oxygen = sim.player.oxygenSystem
    sim.enemy = sim.makeShip(1)
    apQueueItem({ kind = "trap", eff = "o2_drain" })
    drain()
    equals(oxygen.oxygenLevels[0], 100, "no drain during a fight")
    sim.enemy = nil
    drain()
    for room = 0, oxygen.oxygenLevels:size() - 1 do
        equals(oxygen.oxygenLevels[room], 0, "room " .. room .. " has no air left")
    end
    check(shownKey("trap.o2_drain"), "the player is told")
end)

test("O2 drain trap: never without a working oxygen system, another trap instead", function()
    sim.startRun(true)
    local oxygen = sim.player.oxygenSystem
    oxygen.healthState.first = 0
    springTrapNow("o2_drain")
    equals(oxygen.oxygenLevels[0], 100, "a broken oxygen system keeps the air in")
    sim.player.oxygenSystem = nil
    springTrapNow("o2_drain")
    check(not sim.player.bDestroyed, "a ship without oxygen system takes another trap")
end)

test("O2 drain trap: a broken oxygen system lights a fire and says why", function()
    sim.startRun(true)
    apNotifyResetForTesting()
    sim.player.oxygenSystem.healthState.first = 0
    apQueueItem({ kind = "trap", eff = "o2_drain" })
    drain()
    check(shownKey("trap.o2_drain.down"), "the player knows why it is a fire, with no room number")
end)

test("O2 drain trap: with the hull breached the rooms keep some air", function()
    sim.startRun(true)
    apNotifyResetForTesting()
    sim.hullBreaches = { {} }
    local oxygen = sim.player.oxygenSystem
    apQueueItem({ kind = "trap", eff = "o2_drain" })
    drain()
    sim.hullBreaches = nil
    equals(oxygen.oxygenLevels[0], apTrapLimits.drainAirWithBreach, "the air stops at the floor")
    check(shownKey("trap.o2_drain.breach"), "and the player is told")
end)

test("O2 drain trap: a badly hurt crew member gets air back, a healthy one does not", function()
    sim.startRun(true)
    local oxygen = sim.player.oxygenSystem
    local hurt, fine = sim.player.vCrewList[0], sim.player.vCrewList[1]
    hurt.iRoomId, fine.iRoomId = 0, 1
    hurt.health.first, hurt.health.second = 20, 100
    fine.health.first, fine.health.second = 100, 100
    apQueueItem({ kind = "trap", eff = "o2_drain" })
    drain()
    sim.tick(12)
    check(oxygen.oxygenLevels[0] >= apTrapLimits.drainGuardAir, "the hurt one has air")
    equals(oxygen.oxygenLevels[1], 0, "the other room stays empty")
end)

test("hull breach trap: not on a ship short of air, a fire instead", function()
    sim.startRun(true)
    local oxygen = sim.player.oxygenSystem
    for room = 0, oxygen.oxygenLevels:size() - 1 do
        oxygen:ModifyRoomOxygen(room, -100)
    end
    local before = sim.player.ship.breaches and #sim.player.ship.breaches or 0
    springTrapNow("breach")
    check(sim.logged("falling back to fire"), "the breach gives way to a fire")
    equals(sim.player.ship.breaches and #sim.player.ship.breaches or 0, before, "no hole in the hull")
end)

test("TrapLink: an oxygen trap from another game drains the air", function()
    equals(apTrapLinkTranslate("Oxygen Trap"), "o2_drain", "'Oxygen'")
    equals(apTrapLinkTranslate("Suffocation Trap"), "o2_drain", "'Suffocation'")
    equals(apTrapLinkTranslate("Boarding Trap"), "boarding", "'Boarding' sends intruders aboard")
    equals(apTrapLinkTranslate("Intruder Trap"), "boarding", "'Intruder' too")
    equals(apTrapLinkTranslate("Invader Trap"), "boarding", "and 'Invader'")
end)

test("trap: the message names the system the way the game names it", function()
    sim.startRun(true)
    sim.clearLog()
    springTrapNow("system_damage")
    check(sim.shown("Shields") or sim.shown("Engines") or sim.shown("Medbay")
          or sim.shown("Weapon Control") or sim.shown("Piloting") or sim.shown("Oxygen"),
          "a game system name is shown")
    check(not sim.shown("shields") and not sim.shown("medbay") and not sim.shown("weapons"),
          "and no blueprint id reaches the screen")
end)

test("trap: a system is damaged, never disabled", function()
    sim.startRun(true)
    local systems = sim.player.vSystemList
    for i = 0, systems:size() - 1 do
        systems[i].healthState.first = 2
    end
    for _ = 1, 10 do
        springTrapNow("system_damage")
    end
    local dead = 0
    for i = 0, systems:size() - 1 do
        if systems[i].healthState.first < _G.apTrapLimits.systemFloor then
            dead = dead + 1
        end
    end
    equals(dead, 0, "no system below the floor")
end)

test("trap: the rebel fleet isn't pushed indefinitely", function()
    sim.startRun(true)
    for _ = 1, 20 do
        springTrapNow("fleet_advance")
    end
    check(sim.pursuit <= _G.apTrapLimits.pursuitCeiling,
          "the fleet was pushed " .. sim.pursuit .. " times, cap "
          .. _G.apTrapLimits.pursuitCeiling)
end)

test("trap: the fleet cap resets to zero every run", function()
    sim.startRun(true)
    for _ = 1, 20 do
        springTrapNow("fleet_advance")
    end
    local first = sim.pursuit
    check(first > 0, "the first run did push the fleet")

    sim.reset()
    sim.startRun(true)
    springTrapNow("fleet_advance")
    equals(sim.pursuit, 1, "the new run can be pushed again")
end)

test("trap: an impossible trap falls back, it doesn't vanish", function()
    sim.startRun(true)
    sim.player.ship.hullIntegrity.first = _G.apTrapLimits.hullFloor
    sim.clearLog()
    springTrapNow("hull_damage")
    check(sim.logged("falling back to"), "the log names the fallback")
    check(shownKey("trap.sprung"), "and the player sees that something happened")
end)

test("trap: when nothing more is possible, the mod says so", function()
    sim.startRun(true)
    sim.player.ship.hullIntegrity.first = _G.apTrapLimits.hullFloor
    sim.player.fuel_count = _G.apTrapLimits.fuelFloor
    local systems = sim.player.vSystemList
    for i = 0, systems:size() - 1 do
        systems[i].healthState.first = _G.apTrapLimits.systemFloor
    end
    local failing = function() error("engine unavailable") end
    sim.player.StartFire = failing
    sim.player.DamageArea = failing
    sim.player.GetRandomRoomCenter = failing
    sim.player.ship.BreachRandomHull = failing

    sim.clearLog()
    springTrapNow("hull_damage")
    check(shownKey("trap.fizzled"),
          "the player is told the trap couldn't do anything")
    equals(sim.errors, 0, "and nothing is reported to the engine")
end)

test("trap: the player knows it comes from Archipelago, not the game", function()
    sim.startRun(true)
    sim.player.ship.hullIntegrity.first = 20
    sim.clearLog()
    springTrapNow("fire")
    check(shownKey("trap.sprung"), "the message is marked as a trap")
end)

test("trap: no trap destroys the ship, whatever the situation", function()
    for _, effect in ipairs({ "fire", "breach", "fuel_leak", "system_damage",
                              "hull_damage", "fleet_advance" }) do
        sim.reset()
        sim.startRun(true)
        sim.player.ship.hullIntegrity.first = 1
        sim.player.fuel_count = 0
        springTrapNow(effect)
        check(not sim.player.bDestroyed, effect .. " didn't destroy the ship")
        check(sim.player.ship.hullIntegrity.first >= 1, effect .. " left at least one point")
    end
end)

test("weapons, drones and augments are delivered", function()
    sim.startRun(true)
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3" })
    apQueueItem({ kind = "drone", bp = "DEFENSE_1" })
    apQueueItem({ kind = "augment", bp = "SCRAP_COLLECTOR" })
    drain()

    equals(sim.delivered(), 2, "the weapon and drone are delivered")
    equals(#sim.player._augments, 1, "the augment is installed on the ship")
end)

test("a delivered weapon is mounted if there is a slot, otherwise stored in cargo", function()
    sim.startRun(true)
    sim.slots.weapon = 1
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3" })
    apQueueItem({ kind = "weapon", bp = "BEAM_2" })
    drain()
    equals(#sim.equipped.weapon, 1, "the first takes the free slot")
    equals(#sim.cargo, 1, "the second goes to cargo, for lack of room")
end)

test("a nonexistent blueprint is REFUSED, not silently swallowed", function()
    sim.startRun(true)
    apQueueItem({ kind = "weapon", bp = "BURST_LASER_2" })
    drain()
    equals(sim.delivered(), 0, "nothing is added")
    check(sim.logged("unknown blueprint, item NOT delivered"), "and the refusal is logged")
    check(shownKey("item.unknown"), "and the player is warned on screen")
end)

test("the game is the authority on a blueprint's type", function()
    sim.startRun(true)
    apQueueItem({ kind = "weapon", bp = "DEFENSE_1" })
    drain()
    equals(sim.delivered(), 1, "the item is delivered anyway")
    check(sim.logged("kind corrected"), "and the correction is traced")
end)

test("a received item makes an unfindable object available", function()
    sim.weaponBlueprints.MISSILES_2 = 0
    sim.resetBlueprints()
    _G.apInventory = { ships = {}, shopAvailability = { MISSILES_2 = 1 } }
    apApplyShopRules()

    local desc = sim.rarityFor("MISSILES_2", 0)
    check(desc.rarity > 0, "the unfindable object can now be generated")
    check(desc.rarity >= 3, "but it stays rare on the first copy (got: " .. desc.rarity .. ")")
end)

test("an augment received with all three slots taken waits for a free slot", function()
    sim.startRun(true)
    _G.apShopConfig.deliver = true
    sim.player._augments = { "SCRAP_COLLECTOR", "SCRAP_COLLECTOR", "SCRAP_COLLECTOR" }
    sim.clearLog()
    apApplyShopItem({ kind = "shop", bp = "ENERGY_SHIELD", display = "Shield Charge Booster" })
    drain(6)
    equals(#sim.player._augments, 3, "nothing forced into a full set")
    local waiting = apT("item.waiting", { name = "Shield Charge Booster" })
    local shown, logged = 0, 0
    for _, line in ipairs(sim.screen) do
        if line:find(waiting, 1, true) then shown = shown + 1 end
    end
    for _, line in ipairs(sim.log) do
        if line:find("delivery deferred for ENERGY_SHIELD", 1, true)
            or line:find("kind corrected for ENERGY_SHIELD", 1, true) then
            logged = logged + 1
        end
    end
    equals(shown, 1, "the player is told once that it waits")
    equals(logged, 2, "and the log says it once, not at every try")
    table.remove(sim.player._augments)
    sim.jumpArrive()
    drain()
    check(sim.player:HasAugmentation("ENERGY_SHIELD"), "once a slot is free, the augment comes aboard")
end)

test("the goal message stays on screen through the burst of items that follows", function()
    apNotifyResetForTesting()
    apNotifyKept(apT("goal.reached"))
    for index = 1, 8 do apNotifyStatus("line " .. index) end
    local kept = false
    for _, toast in ipairs(apToastsForTesting()) do
        if toast.text == apT("goal.reached") then kept = true end
    end
    check(kept, "still shown after eight other messages")
    equals(#apToastsForTesting(), 4, "and the screen still holds four at most")
end)

test("many augments waiting at once make one line, not a flood", function()
    local names = { "REPAIR_ARM", "ION_ARMOR", "FIRE_EXTINGUISHERS", "O2_MASKS" }
    for _, name in ipairs(names) do sim.augBlueprints[name] = sim.augBlueprints[name] or 3 end
    sim.resetBlueprints()
    _G.apRunStartCheckForTesting = false
    sim.startRun(true)
    _G.apShopConfig.deliver = true
    sim.player._augments = { "SCRAP_COLLECTOR", "SCRAP_COLLECTOR", "SCRAP_COLLECTOR" }
    sim.clearLog()
    for _, name in ipairs(names) do
        apApplyShopItem({ kind = "shop", bp = name, display = name })
    end
    drain()
    check(sim.shown(apT("item.waiting.many", { n = 4 })), "one line counts them")
    check(not sim.shown(apT("item.waiting", { name = "REPAIR_ARM" })), "instead of one line each")
end)

test("with slots and cargo full, only a few weapons per beacon go to the over capacity box, the rest wait for a jump", function()
    sim.startRun(true)
    sim.slots.weapon = 0
    sim.cargoCap = 0
    for _ = 1, 10 do
        apQueueItem({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam" })
    end
    sim.tick(240)
    equals(#sim.overflow, 4, "four in the box")
    check(#_G.apFillerPendingForTesting() == 6, "the other six wait instead of piling up")
    sim.overflow = {}
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.overflow, 4, "after the jump empties the box, four more come")
    check(apDeliverEquipment({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam", chosen = true }),
        "a weapon picked in the start-of-run menu is never held back")
end)

test("with weapon slots and the cargo hold full, weapons and drones wait for room instead of the box", function()
    sim.startRun(true)
    sim.slots.weapon = 0
    sim.slots.drone = 0
    sim.cargoCap = 4
    sim.cargo = { "BEAM_2", "BEAM_2", "BEAM_2", "BEAM_2" }
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    apQueueItem({ kind = "drone", bp = "DEFENSE_1", display = "Defense Drone Mark I" })
    sim.tick(240)
    equals(#sim.overflow, 0, "nothing goes to the over capacity box, which a jump would empty")
    equals(#_G.apFillerPendingForTesting(), 2, "both wait in the queue")
    check(sim.shown(apT("item.waiting.many", { n = 2 })), "the player is told, in one line")
    equals(_G.apFillerWaitingItems()[1].reason, "cargo", "and the Journal says why")
    sim.clearLog()
    sim.tick(240)
    check(not shownKey("item.waiting.many"), "once, not at every retry")
    table.remove(sim.cargo)
    sim.tick(240)
    equals(#sim.cargo, 3, "a slot freed during the stay stays free: selling does not refill it")
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.cargo, 4, "the next arrival fills it")
    equals(#_G.apFillerPendingForTesting(), 1, "the other keeps waiting")
    sim.cargo = {}
    sim.jumpArrive()
    sim.tick(240)
    equals(#_G.apFillerPendingForTesting(), 0, "and it comes when there is room")
    sim.cargoCap = 999
end)

test("a weapon held back by the beacon limit, then by a full cargo hold, still says why it waits", function()
    sim.startRun(true)
    sim.slots.weapon = 0
    sim.cargoCap = 4
    sim.cargo = {}
    for _ = 1, 4 do apQueueItem({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam" }) end
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    sim.tick(240)
    equals(#sim.cargo, 4, "four per beacon fill the cargo hold")
    equals(#_G.apFillerPendingForTesting(), 1, "the fifth waits for the next beacon")
    sim.clearLog()
    sim.jumpArrive()
    sim.tick(240)
    equals(#_G.apFillerPendingForTesting(), 1, "next beacon: the cargo hold is full, it still waits")
    equals(_G.apFillerWaitingItems()[1].reason, "cargo", "and the Journal says the cargo hold is full")
    check(sim.shown(apT("item.waiting", { name = "Burst Laser Mark III" })),
        "and the player is told once, now that it is really held back, not for the beacon limit")
    sim.cargo = {}
    sim.cargoCap = 999
    sim.tick(240)
end)

test("a weapon whose copy waits counts as received only once the copy is aboard", function()
    sim.startRun(true)
    _G.apShopConfig.deliver = true
    local marked = {}
    local restore = stub("apNetItemDelivered", function(index) marked[#marked + 1] = index return true end)
    for _ = 1, 4 do apQueueItem({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam" }) end
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 7 })
    sim.tick(240)
    equals(#marked, 0, "held back by the beacon limit: not marked yet")
    sim.jumpArrive()
    sim.tick(240)
    restore()
    equals(marked[#marked], 7, "marked once the copy lands")
end)

test("a copy still owed when the game closes comes aboard in the next run, not only in the catalogue", function()
    sim.startRun(true)
    apShopForgetSeed()
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    local marked = {}
    local restore = stub("apNetItemDelivered", function(index) marked[#marked + 1] = index return true end)
    for _ = 1, 4 do apQueueItem({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam" }) end
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 7 })
    sim.tick(240)
    equals(#marked, 0, "held back by the beacon limit")

    apFillerResetForTesting()
    apShopForgetSeed()
    sim.started = false
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 7 })
    sim.tick(240)
    equals(#marked, 0, "at the menu of the next launch, the item is not taken as done")
    local before = sim.delivered()
    sim.startRun(false)
    sim.tick(240)
    restore()
    equals(sim.delivered(), before + 1, "the copy comes aboard once the run is back")
    equals(marked[#marked], 7, "and only then is the item marked")
    apShopForgetSeed()
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 7, isReplay = true })
    sim.tick(240)
    equals(sim.delivered(), before + 1, "a later replay does not give it a second time")
end)

test("a copy put aboard comes back after a crash, until the run is saved at the next jump", function()
    sim.startRun(true)
    apShopForgetSeed()
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 3 })
    sim.tick(240)
    equals(#sim.equipped.weapon, 1, "the copy comes aboard")

    -- The game crashes: the run comes back as FTL saved it, before the copy.
    apFillerResetForTesting()
    apShopForgetSeed()
    sim.equipped.weapon = {}
    sim.startRun(false)
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 3, isReplay = true })
    sim.tick(240)
    equals(#sim.equipped.weapon, 1, "the copy comes aboard again")

    -- This time FTL saved it: after a jump, a restart does not give it again.
    sim.jumpArrive()
    apFillerResetForTesting()
    apShopForgetSeed()
    sim.startRun(false)
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 3, isReplay = true })
    sim.tick(240)
    equals(#sim.equipped.weapon, 1, "no second copy once the run was saved")
end)

test("a copy owed after a crash is not given twice when the saved run already has it", function()
    sim.startRun(true)
    apShopForgetSeed()
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 3 })
    sim.tick(240)
    equals(#sim.cargo + #sim.equipped.weapon, 1, "the copy comes aboard")

    -- The game is closed without a jump, but FTL saved the run on the way out.
    apFillerResetForTesting()
    apShopForgetSeed()
    sim.equipped.weapon = {}
    sim.cargo = { "BEAM_2" }
    sim.startRun(false)
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 3, isReplay = true })
    sim.tick(240)
    equals(#sim.cargo + #sim.equipped.weapon, 1, "the saved copy is enough")
end)

test("a copy still waiting at SAVE + QUIT comes aboard after CONTINUE, even when the ship has the same one already", function()
    for _, case in ipairs({ { family = "weapon", bp = "BEAM_2", display = "Halberd Beam" },
                            { family = "drone", bp = "DEFENSE_1", display = "Defense Drone I" } }) do
        sim.startRun(true)
        apShopForgetSeed()
        apShopForgetOwed(apSeedFingerprint())
        apFillerResetForTesting()
        _G.apShopConfig.deliver = true
        local marked = {}
        local restore = stub("apNetItemDelivered", function(index) marked[#marked + 1] = index return true end)
        -- The ship starts with one, every slot and the cargo hold are full: the copy of the item waits.
        sim.slots.weapon, sim.slots.drone = 1, 1
        sim.equipped.weapon, sim.equipped.drone = {}, {}
        sim.equipped[case.family] = { case.bp }
        sim.equipped[case.family == "weapon" and "drone" or "weapon"] = { case.family == "weapon" and "COMBAT_1" or "LASER_BURST_3" }
        sim.cargo = { "MISSILES_2", "MISSILES_2", "MISSILES_2", "MISSILES_2" }
        apQueueItem({ kind = "shop", bp = case.bp, display = case.display, index = 11 })
        sim.jumpArrive()
        sim.tick(240)
        equals(#apFillerWaitingItems(), 1, case.bp .. ": the copy waits")

        -- SAVE + QUIT closes FTL with no jump in between; at the next launch the server sends the item again.
        apFillerResetForTesting()
        apShopForgetSeed()
        sim.started = false
        apQueueItem({ kind = "shop", bp = case.bp, display = case.display, index = 11 })
        sim.tick(240)
        sim.startRun(false)
        sim.cargo = {}
        sim.jumpArrive()
        sim.tick(240)
        restore()
        local held = 0
        for _, bp in ipairs(sim.equipped[case.family]) do if bp == case.bp then held = held + 1 end end
        for _, bp in ipairs(sim.cargo) do if bp == case.bp then held = held + 1 end end
        equals(held, 2, case.bp .. ": the copy comes aboard next to the one the ship had, it is not taken for it")
        equals(marked[#marked], 11, case.bp .. ": and only then is the item marked")
        check(not sim.logged("owed copy already in the saved run: " .. case.bp), case.bp .. ": never said to be aboard")
    end
    sim.slots.weapon, sim.slots.drone = 4, 2
    sim.equipped.weapon, sim.equipped.drone = {}, {}
    sim.cargo = {}
end)

test("a copy put aboard is not given twice after CONTINUE when the ship had the same one already", function()
    sim.startRun(true)
    apShopForgetSeed()
    apShopForgetOwed(apSeedFingerprint())
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    sim.slots.weapon = 4
    sim.equipped.weapon = { "BEAM_2" }
    sim.cargo = {}
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 12 })
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.equipped.weapon, 2, "the copy comes aboard next to the start weapon")
    -- SAVE + QUIT before the next jump: FTL saved the run with the copy.
    apFillerResetForTesting()
    apShopForgetSeed()
    sim.started = false
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 12 })
    sim.tick(240)
    sim.startRun(false)
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.equipped.weapon, 2, "no second copy: the saved run already holds both")
    equals(apShopItemState("BEAM_2").copy, "aboard", "and the Journal says the copy is aboard, not waiting")

    -- A crash this time: the run comes back as FTL saved it, with the start weapon only. The copy is owed again.
    sim.startRun(true)
    apShopForgetSeed()
    apShopForgetOwed(apSeedFingerprint())
    apFillerResetForTesting()
    sim.equipped.weapon = { "BEAM_2" }
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 13 })
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.equipped.weapon, 2, "the copy comes aboard next to the start weapon")
    apFillerResetForTesting()
    apShopForgetSeed()
    sim.equipped.weapon = { "BEAM_2" }
    sim.started = false
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 13, isReplay = true })
    sim.tick(240)
    sim.startRun(false)
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.equipped.weapon, 2, "the start weapon alone is not taken for the copy: it comes aboard again")
    sim.equipped.weapon = {}
end)

test("a weapon still waiting when the game closes comes aboard in the next run, not only in the catalogue", function()
    sim.startRun(true)
    apShopForgetSeed()
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    local marked = {}
    local restore = stub("apNetItemDelivered", function(index) marked[#marked + 1] = index return true end)
    sim.enemy = sim.makeShip(1)
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 9 })
    sim.tick(240)
    equals(#marked, 0, "held back by the fight")

    -- The game is closed in the middle of the fight; at the next launch the server sends the item again.
    apFillerResetForTesting()
    apShopForgetSeed()
    sim.enemy = nil
    sim.started = false
    apQueueItem({ kind = "shop", bp = "BEAM_2", display = "Halberd Beam", index = 9 })
    sim.tick(240)
    equals(#marked, 0, "at the menu, the item is not taken as done")
    local before = sim.delivered()
    sim.startRun(false)
    sim.tick(240)
    restore()
    equals(sim.delivered(), before + 1, "the copy comes aboard once the run is back")
    equals(marked[#marked], 9, "and only then is the item marked")
end)

test("a bundle unlocks each of its weapons, puts each aboard, and counts as received once", function()
    sim.startRun(true)
    apShopForgetSeed()
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    applySeed({ kinds = { "filler", "shop", "bundle" }, items = {
        ["Weapon Bundle 1"] = { k = "bundle", bps = { "BEAM_2", "LASER_BURST_3" },
                                names = { "Halberd Beam", "Burst Laser Mark III" } } } })
    local marked = {}
    local restore = stub("apNetItemDelivered", function(index) marked[#marked + 1] = index return true end)
    local before = sim.delivered()
    apReceiveItem("Weapon Bundle 1", "Nina", false, 5)
    sim.tick(240)
    restore()
    equals(sim.delivered(), before + 2, "both weapons come aboard")
    equals(_G.apInventory.shopAvailability.BEAM_2, 1, "the first one is now sold in stores")
    equals(_G.apInventory.shopAvailability.LASER_BURST_3, 1, "and so is the second")
    equals(#marked, 1, "the bundle is marked received once")
    equals(marked[1], 5, "with its own number")
end)

test("further copies make the object more common", function()
    sim.weaponBlueprints.BEAM_2 = 4
    sim.resetBlueprints()
    _G.apInventory = { ships = {}, shopAvailability = { BEAM_2 = 3 } }
    apApplyShopRules()
    local desc = sim.rarityFor("BEAM_2", 4)
    equals(desc.rarity, 1, "three copies from 4 bring it to the most common")
end)

test("a new seed puts back the shop rarities the old one made more common", function()
    sim.weaponBlueprints.BEAM_2 = 4
    sim.resetBlueprints()
    _G.apInventory = { ships = {}, shopAvailability = { BEAM_2 = 3 } }
    apApplyShopRules()
    equals(sim.rarityFor("BEAM_2", 4).rarity, 1, "the old seed made it common")
    apShopForgetSeed()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplyShopRules()
    equals(sim.rarityFor("BEAM_2", 4).rarity, 4, "the new seed starts from the game's own rarity")
end)

test("applying it twice doesn't drift the rarity", function()
    sim.weaponBlueprints.LASER_BURST_3 = 5
    sim.resetBlueprints()
    _G.apInventory = { ships = {}, shopAvailability = { LASER_BURST_3 = 2 } }
    apApplyShopRules()
    local first = sim.rarityFor("LASER_BURST_3", 5).rarity
    apApplyShopRules()
    apApplyShopRules()
    equals(sim.rarityFor("LASER_BURST_3", 5).rarity, first, "idempotent")
end)

test("a made-up blueprint name is reported, not silently applied", function()
    _G.apInventory = { ships = {}, shopAvailability = { NOT_A_REAL_NAME = 2 } }
    sim.clearLog()
    apApplyShopRules()
    check(sim.logged("unknown blueprint"), "the mod refuses and says so")
end)

test("a shop item makes the object more frequent, for good", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "rarity_boost", deliver = false, baseline = {} })
    sim.startRun(true)

    local before = sim.rarityFor("LASER_BURST_3", 5).rarity
    apQueueItem({ kind = "shop", bp = "LASER_BURST_3" })
    drain()
    check(sim.rarityFor("LASER_BURST_3", 5).rarity < before,
        "the rarity dropped, so the object is more common")
    equals(_G.apInventory.shopAvailability.LASER_BURST_3, 1, "the inventory keeps count")
end)

test("in locked mode, the object disappears from shops until its item arrives", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "locked", deliver = false, baseline = { "BEAM_2" } })
    sim.startRun(true)
    equals(sim.net.shopLocks.BEAM_2, true, "the object is unfindable at first")

    apQueueItem({ kind = "shop", bp = "BEAM_2" })
    drain()
    equals(sim.net.shopLocks.BEAM_2, nil, "the received item makes it appear")
end)

test("a reconnect doesn't relock what's already unlocked", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "locked", deliver = false, baseline = { "BEAM_2" } })
    sim.startRun(true)
    apQueueItem({ kind = "shop", bp = "BEAM_2" })
    drain()
    local unlocked = sim.rarityFor("BEAM_2", 4).rarity
    check(unlocked > 0, "the object is indeed unlocked before reconnecting")

    apShopConfigure({ mode = "locked", deliver = false, baseline = { "BEAM_2" } })
    equals(sim.rarityFor("BEAM_2", 4).rarity, unlocked, "it still is afterward")
end)

test("unlocking an object gives back its original rarity, no more, no less", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.droneBlueprints.COMBAT_1 = 2
    sim.resetBlueprints()
    apShopConfigure({ mode = "locked", deliver = false, baseline = { "COMBAT_1" } })
    sim.startRun(true)
    equals(sim.net.shopLocks.COMBAT_1, true, "removed from shops at first")

    apQueueItem({ kind = "shop", bp = "COMBAT_1" })
    drain()
    equals(sim.rarityFor("COMBAT_1", 2).rarity, 2, "the first item gives it vanilla rarity")

    apQueueItem({ kind = "shop", bp = "COMBAT_1" })
    drain()
    equals(sim.rarityFor("COMBAT_1", 2).rarity, 1, "the second makes it more common")
end)

test("a rare object stays rare when unlocked", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.weaponBlueprints.BEAM_2 = 4
    sim.resetBlueprints()
    apShopConfigure({ mode = "locked", deliver = false, baseline = { "BEAM_2" } })
    sim.startRun(true)
    apQueueItem({ kind = "shop", bp = "BEAM_2" })
    drain()
    equals(sim.rarityFor("BEAM_2", 4).rarity, 4, "it gets back its starting rarity, no better")
end)

test("immediate delivery gives one copy, and only one", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    sim.startRun(true)

    apQueueItem({ kind = "shop", bp = "LASER_BURST_3" })
    apQueueItem({ kind = "shop", bp = "LASER_BURST_3" })
    drain()
    equals(sim.delivered(), 1, "two items received, only one copy delivered")
    equals(_G.apInventory.shopAvailability.LASER_BURST_3, 2, "but both count in the shop")
end)

test("a shop object is announced once when it unlocks, and its copy once when it comes aboard", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    sim.startRun(true)
    sim.clearLog()

    apQueueItem({ kind = "shop", bp = "MISSILES_2", display = "Artemis Missiles", sender = "Nina" })
    drain()

    local shownCount = 0
    for _, line in ipairs(sim.screen) do
        if line:find("Artemis Missiles", 1, true) then
            shownCount = shownCount + 1
        end
    end
    equals(shownCount, 2, "one line when it unlocks, one when its copy lands at the next arrival")
    check(shownKey("shop.unlocked", { item = "Artemis Missiles" }), "the first says it is sold in stores now")
    equals(sim.delivered(), 1, "the copy is delivered anyway")
end)

test("waiting items: one line the first time they are held back, nothing more at the next jumps", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopForgetSeed()
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    sim.startRun(true)
    apNotifyResetForTesting()
    sim.slots.weapon, sim.slots.drone = 0, 0
    sim.cargoCap = 4
    sim.cargo = { "BEAM_2", "BEAM_2", "BEAM_2", "BEAM_2" }
    apApplyShopItem({ kind = "shop", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    apApplyShopItem({ kind = "shop", bp = "MISSILES_2", display = "Artemis Missiles" })
    apApplyShopItem({ kind = "shop", bp = "DEFENSE_1", display = "Defense Drone Mark I" })
    sim.clearLog()
    for _ = 1, 3 do
        sim.jumpArrive()
        sim.tick(240)
    end
    local lines = 0
    for _, line in ipairs(sim.screen) do
        if line:find(apT("item.waiting.many", { n = 3 }), 1, true) then lines = lines + 1 end
    end
    equals(lines, 1, "the three held back make one line, said once over three jumps")
    check(not shownKey("item.waiting"), "and no line for each of them")
    equals(#_G.apFillerWaitingItems(), 3, "the Journal keeps listing them")
    for _, item in ipairs(_G.apFillerWaitingItems()) do
        equals(item.reason, "cargo", item.bp .. ": the Journal says why, the same at each jump")
    end
    sim.cargo = {}
    sim.cargoCap = 999
    sim.slots.weapon, sim.slots.drone = 4, 2
    sim.clearLog()
    sim.jumpArrive()
    sim.tick(240)
    equals(#_G.apFillerWaitingItems(), 0, "with room, all come aboard")
    local together = apT("item.aboard", { item = table.concat({ apBlueprintLabel("LASER_BURST_3", "Burst Laser Mark III"),
        apBlueprintLabel("MISSILES_2", "Artemis Missiles"), apBlueprintLabel("DEFENSE_1", "Defense Drone Mark I") }, ", ") })
    check(sim.shown(together), "copies that come aboard late say so plainly, the three in one line")
    local aboardLines = 0
    for _, line in ipairs(sim.screen) do
        if line:find(apT("item.aboard", { item = "" }), 1, true) then aboardLines = aboardLines + 1 end
    end
    equals(aboardLines, 1, "one line, not one for each")
    check(not shownKey("item.received", { item = "Burst Laser Mark III" }), "not as if it were a new item")
end)

test("waiting items: the same item said waiting twice makes one line, a new one makes its own", function()
    apNotifyResetForTesting()
    sim.clearLog()
    -- Both still wait between the two lines: an item said again once nothing waits any more is a new story.
    local restore = stub("apFillerWaitingItems", function() return { { bp = "BOMB_FIRE", label = "Fire Bomb" } } end)
    apNotifyWaiting("Fire Bomb")
    apNotifyFlushForTesting()
    apNotifyWaiting("Fire Bomb")
    apNotifyFlushForTesting()
    local lines = 0
    for _, toast in ipairs(apToastsForTesting()) do
        if toast.text == apT("item.waiting", { name = "Fire Bomb" }) then lines = lines + 1 end
    end
    equals(lines, 1, "said once")
    apNotifyWaiting("Halberd Beam")
    apNotifyWaiting("Charge Gun")
    apNotifyFlushForTesting()
    check(sim.shown(apT("item.waiting.many", { n = 2 })), "two new ones in the same moment: one line counts them")
    restore()
    apNotifyResetForTesting()
end)

test("items: two or three received in the same moment make one line, a single one keeps its sender", function()
    apNotifyResetForTesting()
    apNotifyItem("Drone Parts", nil, true)
    apNotifyItem("Hull Repair", nil, true)
    apNotifyItem("Progressive Weapon Control", "Tester")
    apNotifyFlushForTesting()
    local toasts = apToastsForTesting()
    equals(#toasts, 1, "three items after a fight: one line")
    equals(toasts[1] and toasts[1].text, apT("item.received.list", { items = "Drone Parts, Hull Repair, Progressive Weapon Control" }),
        "naming the three")
    apNotifyResetForTesting()
    apNotifyItem("Hull Repair", "Tester")
    apNotifyFlushForTesting()
    toasts = apToastsForTesting()
    equals(#toasts, 1, "one item: one line")
    check(toasts[1] and toasts[1].text:find("Tester", 1, true) ~= nil, "with who sent it")
    apNotifyResetForTesting()
end)

test("items: sent one after the other a few frames apart, they still make one line", function()
    apNotifyResetForTesting()
    apNotifyItem("Drone Parts", nil, true)
    sim.tick(40)
    apNotifyItem("Hull Repair", nil, true)
    sim.tick(40)
    apNotifyItem("20 Scrap", nil, true)
    sim.tick(90)
    local toasts = apToastsForTesting()
    equals(#toasts, 1, "one line for the three")
    equals(toasts[1] and toasts[1].text, apT("item.received.list", { items = "Drone Parts, Hull Repair, 20 Scrap" }), "naming them")
    -- One that keeps coming does not hold the line back for ever.
    apNotifyResetForTesting()
    for i = 1, 40 do apNotifyItem("Scrap " .. i, nil, true) sim.tick(10) end
    check(#apToastsForTesting() >= 1, "a long stream still shows, a line at most every five seconds")
    apNotifyResetForTesting()
end)

test("items: a burst handed out over two delivery rounds still makes one line", function()
    apFillerResetForTesting()
    sim.startRun(true)
    sim.tick(10)
    apNotifyResetForTesting()
    apQueueItem({ kind = "filler", res = "drone_parts", n = 1, display = "Drone Parts", fromServer = true })
    apQueueItem({ kind = "filler", res = "hull", n = 1, display = "Hull Repair", fromServer = true })
    local ticks = 0
    while apFillerFreshCount() > 0 and ticks < 130 do sim.tick(1) ticks = ticks + 1 end
    equals(apFillerFreshCount(), 0, "the first two are handed out")
    sim.tick(5)
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap", fromServer = true })
    sim.tick(240)
    local toasts = apToastsForTesting()
    equals(#toasts, 1, "one line for the three")
    equals(toasts[1] and toasts[1].text, apT("item.received.list", { items = "Drone Parts, Hull Repair, 20 Scrap" }), "naming them")
    -- One that waits in the queue (no run to put it in) does not hold back the next line.
    apFillerResetForTesting()
    sim.started = false
    apQueueItem({ kind = "filler", res = "hull", n = 1, display = "Hull Repair", fromServer = true })
    sim.tick(130)
    apNotifyResetForTesting()
    apNotifyItem("Progressive Weapon Control", "Nina")
    sim.tick(70)
    equals(#apToastsForTesting(), 1, "a queued item that cannot come yet does not delay the line")
    apFillerResetForTesting()
    apNotifyResetForTesting()
end)

test("waiting items: the line counts everything that waits, the same number as the Journal's tab", function()
    apNotifyResetForTesting()
    sim.clearLog()
    local waiting = {}
    for i = 1, 5 do waiting[i] = { bp = "BEAM_" .. i, label = "Beam " .. i } end
    local restore = stub("apFillerWaitingItems", function() return waiting end)
    apNotifyWaiting("Beam 4")
    apNotifyWaiting("Beam 5")
    apNotifyFlushForTesting()
    restore()
    check(sim.shown(apT("item.waiting.many", { n = 5 })), "five wait in the Journal: the line says five")
    check(not sim.shown(apT("item.waiting.many", { n = 2 })), "not only the two that just joined")
    apNotifyResetForTesting()
end)

test("toasts: the text keeps as much room on the right as on the left, in every language", function()
    apNotifyPlaceRun()
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        apNotifyResetForTesting()
        apNotifyStatus(apT("item.waiting.many", { n = 3 }))
        sim.draws = {}
        apDrawToasts()
        local line = nil
        for _, draw in ipairs(sim.draws) do
            if draw.maxWidth and draw.maxWidth > 0 then line = draw end
        end
        check(line ~= nil, code .. ": the toast is drawn")
        if line then
            local left = line.x - 12
            local right = 12 + 300 - (line.x + line.maxWidth)
            check(right >= left, code .. ": right margin " .. right .. " at least the left one " .. left)
        end
    end
    apLangSet("en", "test")
    apNotifyResetForTesting()
end)

test("a shop object unlocked is announced with the game's name, in the game's language", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "rarity_boost", deliver = false, baseline = {} })
    sim.startRun(true)
    sim.resetBlueprints()
    sim.rarityFor("MISSILES_2", 1).title = sim.textString("Missiles Artemis")
    apQueueItem({ kind = "shop", bp = "MISSILES_2", display = "Artemis Missiles" })
    drain()
    check(shownKey("shop.unlocked", { item = "Missiles Artemis" }), "the banner uses the game's name")
    sim.resetBlueprints()
end)

test("an augment received as a shop item is installed, not put in cargo", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    sim.startRun(true)
    apQueueItem({ kind = "shop", bp = "SCRAP_COLLECTOR" })
    drain()
    equals(#sim.player._augments, 1, "installed on the ship")
    equals(#sim.cargo, 0, "and not stored in cargo")
end)

test("an unknown shop object is refused", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    sim.startRun(true)
    sim.clearLog()
    apQueueItem({ kind = "shop", bp = "IMAGINARY_WEAPON" })
    drain()
    check(sim.logged("shop item NOT applied"), "the mod refuses and says so")
    equals(_G.apInventory.shopAvailability.IMAGINARY_WEAPON, nil, "nothing is counted")
end)

test("hints: the mod says where to look, not just how many are left", function()
    sim.startRun(true)
    _G.apShopSlotCount = 3
    applySeed({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {},
        loc = {
            ["PLAYER_SHIP_HARD:sector:1"] = "Kestrel Cruiser A: Reach sector 1",
            ["PLAYER_SHIP_HARD:sector:2"] = "Kestrel Cruiser A: Reach sector 2",
            ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship",
            ["shop:1"] = "Archipelago Shop 1",
        },
    })

    local leads = apNextLeads(3)
    check(#leads > 0, "at least one hint")
    for _, lead in ipairs(leads) do
        check(lead.name ~= nil and #lead.name > 0, "each hint carries a readable name")
        check(not lead.name:find("PLAYER_SHIP", 1, true),
              "and it's the Archipelago name: " .. lead.name)
        check(not lead.name:find("shop:", 1, true), "not the shop key: " .. lead.name)
    end
end)

test("hints: a location already done is no longer offered", function()
    sim.startRun(true)
    _G.apShopSlotCount = 0
    applySeed({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {},
        loc = { ["PLAYER_SHIP_HARD:sector:1"] = "Kestrel Cruiser A: Reach sector 1" },
    })
    local before = #apNextLeads(3)
    apSendCheck("PLAYER_SHIP_HARD:sector:1", "done")
    local after = #apNextLeads(3)
    check(after < before, "the hint disappears once the check is sent")
end)

test("hints: no hint is invented outside the seed", function()
    sim.startRun(true)
    _G.apShopSlotCount = 0
    applySeed({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship" },
    })
    local leads = apNextLeads(5)
    equals(#leads, 1, "a single hint, the one that exists")
    equals(leads[1].name, "Kestrel Cruiser A: Defeat the Flagship", "and it's the right one")
end)

test("hints: offline, nothing is offered rather than a guess", function()
    sim.startRun(true)
    equals(#apNextLeads(3), 0, "no hints as long as the seed isn't known")
end)

test("the dashboard says which run we are in", function()
    sim.startRun(true)
    applySeed({
        goal = { kind = "victories", count = 3 },
        start_ship = "PLAYER_SHIP_ROCK",
        seed_name = "42424242",
        links = { death = { enabled = true, trigger = "both", effect = "fire" },
                  energy = { enabled = true }, trap = { enabled = false } },
    })
    local summary = apSeedSummary()
    check(summary ~= nil, "the summary exists once connected")
    equals(summary.ship, "PLAYER_SHIP_ROCK", "it carries the starting ship")
    equals(summary.name, "42424242", "and the seed's name")

    apToggleHud()
    sim.renderGui()
    check(sim.drawnText("3"), "the goal is shown")
    check(sim.drawnText("DeathLink"), "so are active links")
    check(not sim.drawnText("TrapLink"), "and not the inactive ones")
    apToggleHud()
end)

test("the seed summary doesn't exist offline", function()
    sim.startRun(true)
    equals(apSeedSummary(), nil, "nothing to summarize without a seed")
end)

test("the dashboard no longer says where to look next", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    applySeed({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = { ["shop:1"] = "Archipelago Shop 1" },
    })
    apToggleHud()
    sim.renderGui()
    check(not sim.drawnText("Archipelago Shop 1"),
        "the list of places to visit taught the player nothing")
    check(not sim.drawnText("OÙ CHERCHER") and not sim.drawnText("WHERE TO LOOK"),
        "and its header went away with it")
    apToggleHud()
end)

local STATUS_FUNCTIONS = {
    "apCargoStatus", "apCheckStatus", "apContractStatus", "apDeathLinkStatus",
    "apEnergyLinkStatus", "apEventStatus", "apFillerStatus", "apGoalStatus", "apLangStatus",
    "apNetStatus", "apShopGiftsStatus", "apShopStatus", "apSoloStatus", "apSystemStatus",
    "apTrapLinkStatus", "apUnlockStatus",
}

test("status: no status function crashes offline", function()
    sim.startRun(true)
    for _, name in ipairs(STATUS_FUNCTIONS) do
        local fn = _G[name]
        check(type(fn) == "function", name .. " exists")
        if type(fn) == "function" then
            local ok, err = pcall(fn)
            check(ok, name .. " doesn't raise: " .. tostring(err))
        end
    end
end)

test("status: no status function crashes once the seed is applied", function()
    sim.startRun(true)
    _G.apShopSlotCount = 3
    applySeed({
        goal = { kind = "victories", count = 2 },
        loc = { ["shop:1"] = "Archipelago Shop 1" },
        items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 } },
        links = { death = { enabled = true }, energy = { enabled = true },
                  trap = { enabled = true } },
    })
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Nina", item = "Dice", sphere = 1, kind = "progression",
          cost = 40 },
    })
    for _, name in ipairs(STATUS_FUNCTIONS) do
        local ok, err = pcall(_G[name])
        check(ok, name .. " doesn't raise: " .. tostring(err))
    end
    equals(sim.errors, 0, "and nothing is reported to the engine")
end)

test("status: the display utilities respond", function()
    check(#apLangAvailable() >= 6, "at least six supported languages")
    local human = _G.apEnergyLinkHuman and _G.apEnergyLinkHuman(1500) or nil
    check(type(human) == "string" and #human > 0, "joules get formatted")
end)

test("status: the shared pool syncs from the server", function()
    sim.startRun(true)
    local ok = pcall(apEnergyLinkSync, 12000)
    check(ok, "the sync doesn't raise")
    apEnergyLinkStatus()
    check(sim.logged("12000") or sim.logged("J"), "and the status reflects what the server said")
end)

test("status: unlocking all ships at once works", function()
    sim.startRun(true)
    local count = apUnlockAll()
    check(type(count) ~= "boolean", "the function returns a count, not a boolean")
    local unlocked = 0
    for _ in pairs(sim.unlocked) do unlocked = unlocked + 1 end
    check(unlocked > 5, "several ships are unlocked (" .. unlocked .. ")")
end)

test("status: manually unlocking a ship works", function()
    sim.startRun(true)
    check(apUnlock("PLAYER_SHIP_ROCK", 0) ~= false, "unlocking returns a result")
    check(sim.unlocked["PLAYER_SHIP_ROCK"] == true, "and the ship is unlocked")
end)

local function connectNow()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = "{}" })
    sim.tick(1)
end

local function seconds(count)
    sim.tick(count * 60)
end

test("TrapLink: each FTL on the link announces itself on connect, and the others count it as a partner", function()
    apNetResetForTesting()
    apContractResetForTesting()
    apTrapLinkForgetPartner()
    sim.net.calls = {}
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
        links = { trap = { enabled = true } } } })
    sim.net.connected = true
    sim.tick(1)
    local announced = false
    for _, call in ipairs(sim.net.calls) do
        if call[1] == "AnnounceTrapLink" and call.reply == false then announced = true end
    end
    check(announced, "the connection announces this FTL on TrapLink")
    check(not apTrapLinkPartnerSeen(), "alone so far: no partner")
    sim.net.calls = {}
    sim.netEvent("trap_partner", { sender = "Axel", index = 0 })
    sim.tick(1)
    check(apTrapLinkPartnerSeen(), "another FTL announced itself: a partner, without any trap")
    local answered = false
    for _, call in ipairs(sim.net.calls) do
        if call[1] == "AnnounceTrapLink" and call.reply == true then answered = true end
    end
    check(answered, "and it gets an answer, so it counts us too")
    sim.net.calls = {}
    sim.netEvent("trap_partner", { sender = "Axel", index = 1 })
    sim.tick(1)
    equals(sim.netCalls("AnnounceTrapLink"), 0, "an answer is not answered")
    apTrapLinkForgetPartner()
    _G.apTrapLink.enabled = false
    apNetResetForTesting()
end)

test("network: a successful connection is told to the player", function()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {} } })
    sim.tick(1)
    check(_G.apNetState.connected, "the mod knows it's connected")
    check(sim.shown("Navigator"), "and the player sees under which slot")
end)

test("network: slot_data received as a table is applied", function()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = { ["shop:1"] = "Archipelago Shop 1" },
    } })
    sim.tick(1)
    check(_G.apContractState.connected == true, "the seed has been applied")
    equals(apLocationNameFor("shop:1"), "Archipelago Shop 1", "and its tables are in place")
end)

test("network: a refused password says so, and says what to do", function()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "wrong")
    sim.netEvent("refused", { extra = "InvalidPassword" })
    sim.tick(1)
    check(shownKey("net.refused.password"), "the player knows it's the password")
    check(not _G.apNetState.connected, "and the mod doesn't think it's connected")
end)

test("network: after a refusal, a dropped socket doesn't restart the loop", function()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "wrong")
    sim.netEvent("refused", { extra = "InvalidSlot" })
    sim.tick(1)
    sim.clearLog()
    sim.netEvent("disconnected", {})
    sim.tick(1)
    check(_G.apNetState.retryAt == nil, "no reconnection is scheduled")
    local before = sim.netCalls("Connect")
    sim.tick(60 * 120)
    equals(sim.netCalls("Connect"), before, "and none is attempted")
end)

test("network: several refusal reasons are all reported", function()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("refused", { extra = "InvalidSlot,InvalidGame" })
    sim.tick(1)
    check(shownKey("net.refused.slot"), "the slot name")
    check(shownKey("net.refused.game"), "and the game")
end)

test("network: an unknown refusal reason is shown as-is, not swallowed", function()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("refused", { extra = "AReasonThatDoesNotExistYet" })
    sim.tick(1)
    check(sim.shown("AReasonThatDoesNotExistYet"), "the token reaches the screen")
end)

test("network: a refusal with no reason is still reported", function()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("refused", { extra = "" })
    sim.tick(1)
    check(shownKey("net.refused.unknown"), "the player isn't left staring at a silent screen")
end)

test("network: the share of checks done counts only this seed's locations, never past 100 %", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    sim.net.checked = { "Archipelago Shop 1" }
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2" },
    } })
    sim.tick(1)
    apRestoreSentChecks({ "PLAYER_SHIP_HARD:sector:9" })
    equals(apCheckCount().sent, 1, "the key the seed does not have is not counted")
    equals(apCheckCount().total, 2, "out of the seed's two locations")
end)

test("network: checks already done are recovered from the server on reconnect", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    sim.net.checked = { "Archipelago Shop 1", "Archipelago Shop 3" }
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = {
            ["shop:1"] = "Archipelago Shop 1",
            ["shop:2"] = "Archipelago Shop 2",
            ["shop:3"] = "Archipelago Shop 3",
        },
    } })
    sim.tick(1)
    equals(apCheckCount().sent, 2, "the counter shows what the server knows")
    equals(apCheckCount().total, 3, "out of the seed's total")
    check(sim.shown("2"), "and the player learns it, in one line")
end)

test("closing FTL mid-run and coming back tomorrow doesn't double any bonus", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    applySeed({ loc = {}, kinds = { "start" }, items = {
        ["Engines Head Start"] = { k = "start", sys = "engines", n = 2 },
    } })
    sim.netEvent("item", { name = "Engines Head Start", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
    equals(_G.apInventory.startingUpgrades.engines, 2, "the bonus is acquired")

    -- FTL closed and started again: every module starts from nothing.
    apInventoryClear()
    apForgetChecksForTesting()
    apFillerForgetSeed()
    apContractResetForTesting()
    apNetResetForTesting()
    local reactorBeforeResume = sim.powerManager.currentPower.second

    sim.startRun(false)
    sim.powerManager.currentPower.second = reactorBeforeResume
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "start" }, kinds_required = {}, loc = {},
        items = { ["Engines Head Start"] = { k = "start", sys = "engines", n = 2 } },
    } })
    sim.netEvent("item", { name = "Engines Head Start", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    equals(_G.apInventory.startingUpgrades.engines, 2,
        "the inventory is rebuilt identically, not doubled")
    equals(sim.powerManager.currentPower.second, reactorBeforeResume,
        "and the current run doesn't receive its bonuses a second time")
end)

local function headStartSeed(hash)
    return { contract = CONTRACT, kinds = { "start", "shop" }, kinds_required = {}, loc = {}, seed_hash = hash,
             shop = { mode = "rarity_boost", deliver = false, baseline = {} },
             items = { ["Engines Head Start"] = { k = "start", sys = "engines", n = 2 },
                       ["Shields Head Start"] = { k = "start", sys = "shields", n = 1 },
                       ["Halberd Beam"] = { k = "shop", bp = "BEAM_2" } } }
end

local function panelDisconnect()
    apNetDisconnect()
    apContractUnload()
end

local function connectAs(slot, hash, item)
    apNetConnect("ws://localhost:38281", slot, "")
    sim.netEvent("connected", { name = slot, extra = headStartSeed(hash) })
    sim.netEvent("item", { name = item or "Engines Head Start", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
end

local function freshSession()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    apContractResetForTesting()
    apNetResetForTesting()
    sim.startRun(true)
end

test("disconnecting from the panel and connecting again to the same seed doubles nothing", function()
    freshSession()
    connectAs("Navigator", "same-room")
    equals(_G.apInventory.startingUpgrades.engines, 2, "the bonus is acquired")
    panelDisconnect()
    connectAs("Navigator", "same-room")
    equals(_G.apInventory.startingUpgrades.engines, 2, "the server sends it again, it is not added twice")
end)

test("a weapon received stays in the stores after reconnecting", function()
    freshSession()
    connectAs("Navigator", "same-room", "Halberd Beam")
    equals(_G.apInventory.shopAvailability.BEAM_2, 1, "the weapon is counted")
    panelDisconnect()
    connectAs("Navigator", "same-room", "Halberd Beam")
    equals(_G.apInventory.shopAvailability.BEAM_2, 1, "still counted once after reconnecting, not lost")
end)

test("disconnecting from the panel and joining another slot starts the items over", function()
    freshSession()
    connectAs("Navigator", "room-a")
    panelDisconnect()
    connectAs("Captain", "room-a", "Shields Head Start")
    equals(_G.apInventory.startingUpgrades.shields, 1, "the other slot's first item is not skipped")
    equals(_G.apInventory.startingUpgrades.engines, nil, "and nothing is kept from the first slot")
end)

test("items still waiting from the server do not land in solo mode", function()
    freshSession()
    sim.started = false
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = headStartSeed("room-a") })
    apQueueItem({ kind = "filler", res = "fuel", n = 3 })
    equals(#_G.apFillerPendingForTesting(), 1, "a server item waits for a run")
    panelDisconnect()
    check(apSoloStart(true), "solo mode starts")
    equals(#_G.apFillerPendingForTesting(), 0, "the solo seed does not inherit it")
    apSoloStop()
end)

test("items that came with a refused seed arrive when the seed is accepted", function()
    freshSession()
    local refused = headStartSeed("room-a")
    refused.contract = 99
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = refused })
    sim.netEvent("item", { name = "Engines Head Start", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
    equals(_G.apInventory.startingUpgrades.engines, nil, "nothing applied while the seed is refused")
    connectAs("Navigator", "room-a")
    equals(_G.apInventory.startingUpgrades.engines, 2, "the item comes back once the seed is accepted")
end)

test("going through solo mode and back to the server gets every item back", function()
    freshSession()
    connectAs("Navigator", "room-a")
    panelDisconnect()
    check(apSoloStart(true), "solo mode starts")
    apSoloStop()
    connectAs("Navigator", "room-a")
    equals(_G.apInventory.startingUpgrades.engines, 2, "the server's items are applied again after solo")
end)

test("network: a check done elsewhere on the slot shows up without reconnecting", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    sim.net.checked = { "Archipelago Shop 1" }
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2" },
    } })
    sim.tick(1)
    equals(apCheckCount().sent, 1, "one check known at connect")
    sim.net.checked = { "Archipelago Shop 1", "Archipelago Shop 2" }
    sim.tick(10 * 60)
    equals(apCheckCount().sent, 2, "the other one is picked up a few seconds later")
end)

test("network: a recovered check is not resent to the server", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    sim.net.checked = { "Archipelago Shop 1" }
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = { ["shop:1"] = "Archipelago Shop 1" },
    } })
    sim.tick(1)
    local before = sim.netCalls("SendCheck")
    check(apSendCheck("shop:1", "Shop 1") == false, "the check is already done, it doesn't go out again")
    equals(sim.netCalls("SendCheck"), before, "and nothing went out over the network")
end)

test("network: a name the seed doesn't know is not recovered", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    sim.net.checked = { "Archipelago Shop 1", "A location from another world" }
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = { ["shop:1"] = "Archipelago Shop 1" },
    } })
    sim.tick(1)
    equals(apCheckCount().sent, 1, "only the name the seed declares is recovered")
end)

test("network: a first connection says nothing about recovery", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    sim.net.checked = {}
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = { ["shop:1"] = "Archipelago Shop 1" },
    } })
    sim.tick(1)
    check(not shownKey("check.adopted"), "nothing is said")
    equals(apCheckCount().sent, 0, "and the counter does start from zero")
end)

test("network: slot_data arrives as JSON and the mod decodes it", function()
    sim.startRun(true)
    apNetResetForTesting()
    apContractResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")

    local json = '{"contract":1,"kinds":["filler"],"kinds_required":[],"items":{},"loc":{}}'
    sim.netEvent("connected", { name = "Navigator", extra = json })
    sim.tick(1)

    equals(_G.apContractState.connected, true, "the server's seed is applied")
end)

test("network: unreadable slot_data is reported, it isn't silent", function()
    sim.startRun(true)
    apNetResetForTesting()
    apContractResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = '{"contract":1,"kinds":[' })
    sim.tick(1)
    check(not (_G.apContractState.connected == true), "nothing was applied")
    check(shownKey("net.slot_data_unreadable"), "and the player is warned")
end)

test("json: Archipelago's types pass through the decoder", function()
    local t = apJsonDecode('{"a":1,"b":-2.5,"c":"x","d":true,"e":null,"f":[1,2,3],"g":{"h":1}}')
    check(t ~= nil, "the JSON is read")
    equals(t.a, 1, "an integer stays an integer")
    equals(t.b, -2.5, "a negative float passes")
    equals(t.c, "x", "a string passes")
    equals(t.d, true, "a true boolean passes")
    equals(t.e, false, "null becomes false, not nil")
    equals(#t.f, 3, "an array keeps its length")
    equals(t.g.h, 1, "and objects nest")
end)

test("json: escapes and UTF-8 in slot names", function()
    local t = apJsonDecode('{"s":"a\\"b","t":"line\\nnext","u":"\\u00e9","v":"\\ud83d\\ude00"}')
    check(t ~= nil, "the JSON is read")
    equals(t.s, 'a"b', "an escaped quote")
    equals(t.t, "line\nnext", "a line break")
    equals(t.u, "é", "an accented character via \\u")
    equals(#t.v, 4, "an emoji reassembled into four UTF-8 bytes")
end)

test("json: a broken entry returns nil, never a half-filled table", function()
    local broken = {
        '{"a":1', '{"a"1}', '[1,2', '{"a":}', 'tru', '{"a":1}garbage', '', '{"a":"not finished}',
    }
    for _, text in ipairs(broken) do
        local t, err = apJsonDecode(text)
        equals(t, nil, "refused: '" .. text .. "'")
        check(type(err) == "string" and #err > 0, "and says why: " .. tostring(err))
    end
end)

test("network: a lost connection is announced, only once", function()
    sim.startRun(true)
    connectNow()
    sim.clearLog()

    sim.netEvent("disconnected", {})
    sim.tick(1)
    check(not _G.apNetState.connected, "the mod knows it's offline")
    check(shownKey("net.disconnected"), "the player is warned")

    local before = #sim.screen
    sim.netEvent("disconnected", {})
    sim.tick(1)
    equals(#sim.screen - before, 1, "only the new-attempt notice is added")
end)

test("network: after a drop, the mod retries on its own", function()
    sim.startRun(true)
    connectNow()
    sim.netEvent("disconnected", {})
    sim.tick(1)

    local before = sim.netCalls("Connect")
    seconds(4)
    equals(sim.netCalls("Connect"), before, "not yet: the delay hasn't elapsed")
    seconds(2)
    equals(sim.netCalls("Connect"), before + 1, "the attempt went out")
end)

test("network: attempts space out instead of hammering the server", function()
    sim.startRun(true)
    connectNow()

    local delays = {}
    for attempt = 1, 4 do
        sim.netEvent("disconnected", {})
        sim.tick(1)
        local before = sim.netCalls("Connect")
        local waited = 0
        while sim.netCalls("Connect") == before and waited < 120 do
            seconds(1)
            waited = waited + 1
        end
        delays[attempt] = waited
    end
    check(delays[2] > delays[1], "the 2nd wait is longer than the 1st ("
          .. delays[1] .. " then " .. delays[2] .. " s)")
    check(delays[3] > delays[2], "and the 3rd more than the 2nd (" .. delays[3] .. " s)")
    check(delays[4] <= 61, "but it caps out (" .. delays[4] .. " s)")
end)

test("network: the connection's return is reported, and isn't confused with a fresh connection", function()
    sim.startRun(true)
    connectNow()
    sim.netEvent("disconnected", {})
    sim.tick(1)
    seconds(6)
    sim.clearLog()

    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {} } })
    sim.tick(1)
    check(_G.apNetState.connected, "we're connected again")
    check(shownKey("net.reconnected"),
          "the message says it's a RETURN, not a first connection")
end)

test("network: an intentional disconnect doesn't trigger a reconnect", function()
    sim.startRun(true)
    connectNow()
    apNetDisconnect()
    local before = sim.netCalls("Connect")
    seconds(120)
    equals(sim.netCalls("Connect"), before, "no attempt after an intentional disconnect")
end)

test("network: checks done offline go out once the connection returns", function()
    sim.startRun(true)
    connectNow()
    applySeed({ loc = {
        ["a:1"] = "Location A", ["a:2"] = "Location B", ["a:3"] = "Location C",
    } })

    sim.netEvent("disconnected", {})
    sim.tick(1)
    apSendCheck("a:1", "offline")
    apSendCheck("a:2", "offline")
    equals(apPendingCheckCount(), 2, "both checks are waiting")

    local sentNames = {}
    sim.net.calls = {}
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = { ["a:1"] = "Location A", ["a:2"] = "Location B", ["a:3"] = "Location C" },
    } })
    sim.tick(1)

    equals(apPendingCheckCount(), 0, "nothing is waiting anymore")
    equals(sim.netCalls("SendCheck"), 2, "both checks went out to the server")
    check(shownKey("check.resent", { n = 2 }), "and the player knows they were caught up")
end)

test("a jump by the ENEMY ship triggers nothing at all", function()
    sim.startRun(true)
    applySeed({ loc = { ["PLAYER_SHIP_HARD:sector:1"] = "Sector 1" } })
    _G.apEnergyLink.enabled = true
    sim.net.calls = {}
    sim.clearLog()

    local enemy = sim.makeShip(1)
    sim.jumpArrive(enemy)

    equals(apCheckCount().sent, 0, "no sector check is validated")
    check(not sim.logged("JUMP_ARRIVE"), "the mod doesn't even log the arrival")

    sim.jumpArrive(sim.player)
    check(sim.logged("CHECK PLAYER_SHIP_HARD:sector:1"),
        "the player's jump, though, validates its sector")
    check(sim.logged("JUMP_ARRIVE"), "and it is logged")
end)

test("installing a system sends a check, and so does each tier", function()
    sim.startRun(true)
    applySeed({ loc = {
        ["sys:shields"] = "Install Shields",
        ["sys:shields:2"] = "Shields level 2",
        ["sys:engines"] = "Install Engines",
    } })
    sim.net.calls = {}
    sim.clearLog()

    sim.jumpArrive(sim.player)

    check(sim.logged("CHECK sys:shields"), "the installed system goes out as a check")
    check(sim.logged("CHECK sys:shields:2"),
        "and the tier already reached too, since it really is")
    check(sim.logged("CHECK sys:engines"), "every system on the ship counts")
    check(not sim.logged("CHECK sys:shields:8"),
        "but never a tier the ship hasn't reached")
end)

test("an earned achievement becomes a check, with its readable name", function()
    sim.startRun(true)
    applySeed({ loc = { ["ach:ACH_TOUGH_SHIP"] = "Achievement: solid hull" } })
    sim.net.calls = {}
    sim.clearLog()

    sim.earnAchievement("ACH_TOUGH_SHIP", 1)
    sim.jumpArrive()

    check(sim.logged("CHECK ach:ACH_TOUGH_SHIP"), "the achievement is reported, under the expected key")
    check(not sim.shown("ACH_TOUGH_SHIP"), "and the engine's id isn't shown")
end)

test("a Multiverse achievement the seed lists becomes a check, another ship's achievement does not", function()
    sim.startRun(true)
    applySeed({ loc = {
        ["ach:ACH_ACC_DATABASE"] = "MV Achievement: Well Informed",
        ["ach:ACH_STEALTH_TACTICAL"] = "Stealth Cruiser: Tactical Approach",
    } })
    sim.clearLog()

    sim.earnAchievement("ACH_ACC_DATABASE", 0)
    sim.earnAchievement("ACH_STEALTH_TACTICAL", 0)
    sim.jumpArrive()

    check(sim.logged("CHECK ach:ACH_ACC_DATABASE"), "the Multiverse achievement is reported")
    check(sim.logged("Well Informed"), "under its name, which the game's text library does not have")
    check(not sim.logged("Could not find"), "and never as the game's missing-text message")
    check(not sim.logged("CHECK ach:ACH_STEALTH_TACTICAL"), "but not the achievement of a ship not being flown")
end)

test("a locked achievement is not reported", function()
    sim.startRun(true)
    applySeed({ loc = { ["ach:ACH_TOUGH_SHIP"] = "Achievement: solid hull" } })
    sim.net.calls = {}

    sim.clearLog()
    sim.jumpArrive()

    check(not sim.logged("CHECK ach:"), "nothing goes out until it's earned")
end)

test("network: checks done offline survive closing FTL and go out at the next connection", function()
    sim.startRun(true)
    connectNow()
    local loc = { ["a:1"] = "Location A", ["a:2"] = "Location B", ["a:3"] = "Location C" }
    applySeed({ loc = loc })

    sim.netEvent("disconnected", {})
    sim.tick(1)
    apSendCheck("a:1", "offline")
    apSendCheck("a:2", "offline")
    equals(apPendingCheckCount(), 2, "both checks are waiting")

    -- FTL closes: everything in memory is gone, the profile stays.
    apForgetChecksForTesting()
    apContractResetForTesting()
    equals(apPendingCheckCount(), 0, "nothing left in memory")
    applySeed({ loc = loc })
    apSendCheck("a:3", "offline, next session")

    sim.net.calls = {}
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = loc,
    } })
    sim.tick(1)
    equals(sim.netCalls("SendCheck"), 3, "the two checks of the closed session went out, and the new one too")
    equals(apPendingCheckCount(), 0, "nothing is waiting anymore")

    apForgetChecksForTesting()
    apContractResetForTesting()
    applySeed({ loc = loc })
    sim.net.calls = {}
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = loc,
    } })
    sim.tick(1)
    equals(sim.netCalls("SendCheck"), 0, "once taken by the server they are not kept for another session")
end)

test("network: checks kept for one seed are not sent to another", function()
    sim.startRun(true)
    connectNow()
    applySeed({ loc = { ["a:1"] = "Location A" }, seed_hash = "first-seed" })
    sim.netEvent("disconnected", {})
    sim.tick(1)
    apSendCheck("a:1", "offline")
    equals(apPendingCheckCount(), 1, "the check waits for the server")
    local slotBefore = apOwnSlotName()
    check(slotBefore ~= nil, "the slot is known, so only the seed differs below")
    apForgetChecksForTesting()
    apContractResetForTesting()
    applySeed({ loc = { ["a:1"] = "Location A" }, seed_hash = "second-seed" }, slotBefore)
    sim.net.calls = {}
    apResendPendingChecks()
    equals(sim.netCalls("SendCheck"), 0, "another seed does not inherit the waiting check")
    equals(apPendingCheckCount(), 0, "nor counts it")
end)

test("network: a check done offline that the server already knew about is not resent", function()
    sim.startRun(true)
    connectNow()
    applySeed({ loc = { ["a:1"] = "Location A", ["a:2"] = "Location B" } })

    sim.netEvent("disconnected", {})
    sim.tick(1)
    apSendCheck("a:1", "offline")
    apSendCheck("a:2", "offline")
    equals(apPendingCheckCount(), 2, "both are waiting")

    sim.net.checked = { "Location A" }
    sim.net.calls = {}
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = { ["a:1"] = "Location A", ["a:2"] = "Location B" },
    } })
    sim.tick(1)

    equals(sim.netCalls("SendCheck"), 1, "only the check the server doesn't know about goes out")
    equals(apPendingCheckCount(), 0, "and the queue is empty")
    check(sim.logged("the server already knew about"), "the log says why the other one stays")
    check(not shownKey("check.adopted", { n = 1 }), "and it isn't announced as a recovery")
    sim.net.checked = {}
end)

test("network: a check done online is not sent a second time", function()
    sim.startRun(true)
    connectNow()
    applySeed({ loc = { ["a:1"] = "Location A" } })
    sim.net.calls = {}
    apSendCheck("a:1", "online")
    equals(sim.netCalls("SendCheck"), 1, "sent once")
    equals(apPendingCheckCount(), 0, "and nothing pending")

    sim.netEvent("disconnected", {})
    sim.tick(1)
    seconds(6)
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = { ["a:1"] = "Location A" },
    } })
    sim.tick(1)
    equals(sim.netCalls("SendCheck"), 1, "and it doesn't go out again on reconnect")
end)

test("network: the dashboard shows what is waiting for the server", function()
    sim.startRun(true)
    connectNow()
    applySeed({ loc = { ["a:1"] = "Location A" } })
    sim.netEvent("disconnected", {})
    sim.tick(1)
    apSendCheck("a:1", "offline")

    apToggleHud()
    sim.renderGui()
    check(sim.drawnText("1"), "the count is shown")
    check(sim.drawnText("attente") or sim.drawnText("waiting"),
          "and it's presented as pending, not as done")
    apToggleHud()
end)

test("network: a location absent from the seed doesn't clog the queue", function()
    sim.startRun(true)
    connectNow()
    applySeed({ loc = { ["a:1"] = "Location A" } })
    apSendCheck("not:in:the:seed", "outside the seed")
    equals(apPendingCheckCount(), 0, "nothing is waiting")
end)

test("network: an item replayed after reconnecting is not applied twice", function()
    sim.startRun(true)
    connectNow()
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
    local afterFirst = sim.player.currentScrap

    sim.netEvent("disconnected", {})
    sim.tick(1)
    seconds(6)
    sim.netEvent("connected", { name = "Navigator", extra = "{}" })
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
    equals(sim.player.currentScrap, afterFirst, "the scrap wasn't credited twice")
end)

test("scrap delivered behind a weapon that waits is not given again next session", function()
    local seed = { contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, loc = {},
                   seed_hash = "held-back", items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 } } }
    apContractResetForTesting()
    apNetResetForTesting()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    sim.tick(1)
    apNetItemDelivered(0)
    apNetItemDelivered(2)
    -- Item 1, a weapon, is still waiting for a free place when the player quits.

    apContractResetForTesting()
    apNetResetForTesting()
    apFillerForgetSeed()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    sim.tick(1)
    local before = sim.player.currentScrap
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 2 })
    sim.tick(1)
    drain()
    equals(sim.player.currentScrap, before, "the scrap already received is not credited twice")
end)

test("network: another game on the same seed name does not swallow its items as replays", function()
    local seed = { contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, loc = {},
                   seed_hash = "same-name", items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 },
                                                      ["50 Scrap"] = { k = "filler", res = "scrap", n = 50 } } }
    local function session(names)
        apContractResetForTesting()
        apNetResetForTesting()
        apNetConnect("ws://localhost:38281", "Navigator", "")
        sim.netEvent("connected", { name = "Navigator", extra = seed })
        for index, name in ipairs(names) do
            sim.netEvent("item", { name = name, sender = "Nina", index = index - 1 })
        end
        sim.tick(1)
        drain()
        sim.tick(1)
    end
    sim.startRun(true)
    sim.durable = {}
    _G.apReceivedHistory = {}
    session({ "20 Scrap", "20 Scrap" })
    local start = sim.player.currentScrap

    session({ "20 Scrap", "20 Scrap" })
    equals(sim.player.currentScrap, start, "the same game again: nothing is credited twice")

    session({ "50 Scrap" })
    equals(sim.player.currentScrap, start + 50, "a shorter list: the server's item is new, not a replay")
    check(sim.logged("another game on the same seed name"), "the log says why")
    equals(#_G.apReceivedHistory, 1, "the journal starts over with that game's list")
    equals(_G.apReceivedHistory[1].item, "50 Scrap", "and shows its item")

    session({ "20 Scrap", "20 Scrap", "20 Scrap" })
    equals(sim.player.currentScrap, start + 50 + 60, "a longer list with other names: all of it is new")
end)

test("network: a server killed before its save comes back with fewer items, nothing is applied twice", function()
    local seed = { contract = CONTRACT, kinds = { "filler", "archive" }, kinds_required = {}, loc = {},
                   seed_hash = "went-back", items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 },
                                                      ["50 Scrap"] = { k = "filler", res = "scrap", n = 50 },
                                                      ["Archipelago Archive"] = { k = "archive" } } }
    local function send(names)
        for index, name in ipairs(names) do
            sim.netEvent("item", { name = name, sender = "Nina", index = index - 1 })
        end
        sim.tick(1)
        drain()
        sim.tick(1)
    end
    apContractResetForTesting()
    apNetResetForTesting()
    sim.startRun(true)
    sim.durable = {}
    sim.clearLog()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    apInventoryClear()
    send({ "20 Scrap", "Archipelago Archive", "50 Scrap", "Archipelago Archive" })
    local start = sim.player.currentScrap
    equals(apInventory.archives, 2, "two archives")

    -- The server is killed before it saves the third item, and comes back with the first two.
    sim.netEvent("disconnected", {})
    sim.tick(1)
    seconds(6)
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    send({ "20 Scrap", "Archipelago Archive", "50 Scrap" })
    equals(sim.player.currentScrap, start, "the items it still has are not credited again")
    equals(apInventory.archives, 1, "the archives follow the server's list")
    check(sim.logged("nothing is credited twice"), "the log says the server went back")
    check(not sim.logged("another game on the same seed name"), "not taken for another game")

    -- The lost item is sent again: it is the server's third item now, and new.
    sim.netEvent("item", { name = "Archipelago Archive", sender = "Nina", index = 3 })
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 4 })
    sim.tick(1)
    drain()
    equals(apInventory.archives, 2, "the archive sent again counts once")
    equals(sim.player.currentScrap, start + 20, "a new item after that is credited")
end)

test("network: a server killed before its save, again and again, never loses an archive sent after it", function()
    -- Alfred's steps: an archive, the server saves, another archive, the server is killed before saving it,
    -- the mod reconnects by itself, another archive is sent. Archives are not resources: they never move the
    -- consumed count, only the index of the last item seen.
    local seed = { contract = CONTRACT, kinds = { "filler", "archive" }, kinds_required = {}, loc = {},
                   seed_hash = "went-back-archives", items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 },
                                                               ["Archipelago Archive"] = { k = "archive" } } }
    local server = {}
    local function push(name)
        server[#server + 1] = name
        sim.netEvent("item", { name = name, sender = "Nina", index = #server - 1 })
        sim.tick(1)
        drain()
        sim.tick(1)
    end
    local function reconnect()
        sim.netEvent("disconnected", {})
        sim.tick(1)
        seconds(6)
        sim.netEvent("connected", { name = "Navigator", extra = seed })
        for index, name in ipairs(server) do
            sim.netEvent("item", { name = name, sender = "Nina", index = index - 1 })
        end
        sim.tick(1)
        drain()
        sim.tick(1)
    end
    local function serverArchives()
        local n = 0
        for _, name in ipairs(server) do if name == "Archipelago Archive" then n = n + 1 end end
        return n
    end
    apContractResetForTesting()
    apNetResetForTesting()
    sim.startRun(true)
    sim.durable = {}
    sim.clearLog()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    apInventoryClear()
    push("20 Scrap")
    push("Archipelago Archive")
    local start = sim.player.currentScrap
    for cut = 1, 3 do
        push("Archipelago Archive")                 -- saved by the server
        push("Archipelago Archive")                 -- lost: the server is killed before saving it
        server[#server] = nil
        reconnect()
        equals(apInventory.archives, serverArchives(), "cut " .. cut .. ": the archives follow the server's list")
        push("Archipelago Archive")                 -- the next one sent takes the lost one's index
        equals(apInventory.archives, serverArchives(), "cut " .. cut .. ": the archive sent after is delivered")
    end
    equals(sim.player.currentScrap, start, "the scrap is never credited twice")
end)

test("network: a server gone back while items still wait to be delivered does not swallow the next one", function()
    -- The consumed count only moves once an item is delivered (the filler queue waits out fights and jumps):
    -- here it stays behind, and only the index of the last item seen tells that the server lost one.
    local seed = { contract = CONTRACT, kinds = { "filler", "archive" }, kinds_required = {}, loc = {},
                   seed_hash = "went-back-waiting", items = { ["Archipelago Archive"] = { k = "archive" } } }
    local server = {}
    local function push(name)
        server[#server + 1] = name
        sim.netEvent("item", { name = name, sender = "Nina", index = #server - 1 })
        sim.tick(1)
        drain()
        sim.tick(1)
    end
    apContractResetForTesting()
    apNetResetForTesting()
    sim.startRun(true)
    sim.durable = {}
    sim.clearLog()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    apInventoryClear()
    local restore = stub("apNetItemDelivered", function() return false end)
    push("Archipelago Archive")
    push("Archipelago Archive")
    push("Archipelago Archive")
    server[#server] = nil
    sim.netEvent("disconnected", {})
    sim.tick(1)
    seconds(6)
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    for index, name in ipairs(server) do
        sim.netEvent("item", { name = name, sender = "Nina", index = index - 1 })
    end
    sim.tick(1)
    drain()
    equals(apInventory.archives, 2, "the archives follow the server's list")
    check(sim.logged("killed before saving"), "the log says the server went back")
    push("Archipelago Archive")
    equals(apInventory.archives, 3, "the archive sent after is not taken for the lost one")
    restore()
end)

test("after a reset, the scrap of a seed played before arrives again", function()
    local seed = { contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, loc = {},
                   seed_hash = "reset-me", items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 } } }
    apContractResetForTesting()
    apNetResetForTesting()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    sim.tick(1)
    apNetItemDelivered(0)
    apNetItemDelivered(2)
    apNetForgetProgress(nil)

    apContractResetForTesting()
    apNetResetForTesting()
    apFillerForgetSeed()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    sim.tick(1)
    local before = sim.player.currentScrap
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 2 })
    sim.tick(1)
    drain()
    equals(sim.player.currentScrap, before + 20, "the reset forgot everything, this seed's list included")
end)

test("items delivered in order write no extra list to the disk", function()
    local seed = { contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, loc = {},
                   seed_hash = "in-order", items = {} }
    apContractResetForTesting()
    apNetResetForTesting()
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = seed })
    sim.tick(1)
    sim.net.calls = {}
    for index = 0, 9 do apNetItemDelivered(index) end
    local lists = 0
    for _, call in ipairs(sim.net.calls) do
        if call[1] == "RememberState" and tostring(call.key):find("ap_delivered_", 1, true) then lists = lists + 1 end
    end
    equals(lists, 0, "only the count moves when nothing is held back")
end)

for walk = 1, 40 do
test("random weapons held back, jumps and restarts never give scrap twice or lose it (walk " .. walk .. ")", function()
    local seed = { contract = CONTRACT, kinds = { "filler", "shop" }, kinds_required = {}, loc = {},
                   seed_hash = "random-walk",
                   shop = { mode = "rarity_boost", deliver = true, baseline = {} },
                   items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 },
                             ["Engines Head Start"] = { k = "start", sys = "engines", n = 1 },
                             ["Archipelago Archive"] = { k = "archive" } } }
    seed.kinds[#seed.kinds + 1] = "start"
    seed.kinds[#seed.kinds + 1] = "archive"
    -- Only a weapon's first copy goes aboard, and a release sends many at once: bursts of new weapons, so the
    -- beacon limit keeps holding some back.
    for number = 1, 200 do
        sim.weaponBlueprints["TEST_WEAPON_" .. number] = 2
        seed.items["Test Weapon " .. number] = { k = "shop", bp = "TEST_WEAPON_" .. number }
    end
    sim.resetBlueprints()
    local nextWeapon = 0
    local sent = {}
    local function connect(restart)
        if restart then
            apInventoryClear()
            apContractResetForTesting()
            apNetResetForTesting()
            apFillerForgetSeed()
        else
            apNetDisconnect()
            apContractUnload()
        end
        apNetConnect("ws://localhost:38281", "Navigator", "")
        sim.netEvent("connected", { name = "Navigator", extra = seed })
        for index, name in ipairs(sent) do
            sim.netEvent("item", { name = name, sender = "Nina", index = index - 1 })
        end
        sim.tick(1)
    end
    math.randomseed(walk)
    sim.startRun(true)
    sim.slots.weapon = 0
    sim.cargoCap = 0
    connect(true)
    local scrapStart = sim.player.currentScrap
    local scrapSent, startsSent, archivesSent = 0, 0, 0
    for _ = 1, 150 do
        local roll = math.random()
        if roll < 0.45 then
            sent[#sent + 1] = "20 Scrap"
            scrapSent = scrapSent + 1
            sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = #sent - 1 })
        elseif roll < 0.8 then
            for _ = 1, 6 do
                nextWeapon = math.min(nextWeapon + 1, 200)
                sent[#sent + 1] = "Test Weapon " .. nextWeapon
                sim.netEvent("item", { name = sent[#sent], sender = "Nina", index = #sent - 1 })
            end
        elseif roll < 0.85 then
            sim.overflow = {}
            sim.jumpArrive()
        elseif roll < 0.88 then
            sent[#sent + 1] = "Engines Head Start"
            startsSent = startsSent + 1
            sim.netEvent("item", { name = "Engines Head Start", sender = "Nina", index = #sent - 1 })
        elseif roll < 0.9 then
            sent[#sent + 1] = "Archipelago Archive"
            archivesSent = archivesSent + 1
            sim.netEvent("item", { name = "Archipelago Archive", sender = "Nina", index = #sent - 1 })
        elseif roll < 0.94 then
            connect(false)
        elseif roll < 0.96 then
            apNetDisconnect()
            apContractUnload()
            apSoloStart(true)
            apSoloStop()
            connect(false)
        elseif roll < 0.98 then
            -- A refused slot_data comes with the items; the player keeps going and connects again.
            apNetDisconnect()
            local refused = {}
            for key, value in pairs(seed) do refused[key] = value end
            refused.contract = 99
            apNetConnect("ws://localhost:38281", "Navigator", "")
            sim.netEvent("connected", { name = "Navigator", extra = refused })
            for index, name in ipairs(sent) do
                sim.netEvent("item", { name = name, sender = "Nina", index = index - 1 })
            end
            sim.tick(1)
            connect(false)
        else
            connect(true)
        end
        -- A fight now and then: nothing is delivered while an enemy is there.
        if math.random() < 0.2 then
            sim.enemy = sim.enemy == nil and sim.makeShip(1) or nil
        end
        sim.tick(130)
    end
    sim.enemy = nil
    for _ = 1, 60 do
        sim.overflow = {}
        sim.jumpArrive()
        sim.tick(130)
    end
    for number = 1, 200 do sim.weaponBlueprints["TEST_WEAPON_" .. number] = nil end
    sim.resetBlueprints()
    equals(sim.player.currentScrap - scrapStart, scrapSent * 20, "every scrap item counted exactly once")
    equals(_G.apInventory.startingUpgrades.engines or 0, startsSent,
        "and every head start once, through reconnects and restarts")
    equals(_G.apInventory.archives or 0, archivesSent, "and every Archive once")
end)
end

test("a lost run doesn't lose the queued items", function()
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 25 })
    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_TESTE9", display = "Test Key" })

    sim.player.bDestroyed = true
    drain(2)
    equals(#_G.apFillerPendingForTesting(), 1,
        "the filler waits for a ship, the ship key is already stored")

    sim.player = sim.makeShip(0)
    sim.startRun(true)
    drain(2)
    equals(#_G.apFillerPendingForTesting(), 0, "and they're delivered on the next run")
    equals(sim.player.currentScrap, 25, "the scrap did arrive")
end)

test("network: a module error is translated, never echoed to the screen", function()
    sim.startRun(true)
    sim.netEvent("error", { name = "socket", extra = "Connection refused" })
    sim.tick(1)
    check(shownKey("net.error.socket"), "the player reads a sentence in THEIR language")
    check(not sim.shown("Connection refused"), "and not the C++ exception message")
    check(sim.logged("Connection refused"), "which is, however, in the log")
end)

test("network: an unknown error token echoes nothing to the screen", function()
    sim.startRun(true)
    sim.netEvent("error", { name = "a_future_token", extra = "" })
    sim.tick(1)
    check(shownKey("net.error.unknown"), "the player knows there's a network error")
    check(not sim.shown("a_future_token"), "without reading the token")
    check(sim.logged("a_future_token"), "that the log keeps")
end)

test("network: a received death reaches DeathLink with its sender and cause", function()
    apDeathLinkConfigure({ enabled = true, effect = "hull_damage" })
    sim.startRun(true)
    sim.netEvent("death", { sender = "Nina", name = "hull breach" })
    sim.tick(1)
    check(sim.logged("death received from Nina (hull breach)"),
        "the sender is the sender, the cause is the cause")
    check(sim.shown("Nina"), "the player is told who died")
    check(not sim.shown(apT("trap.sprung", { what = "" })), "a death from another world is not called a trap")
end)

test("network: a received trap reaches TrapLink with its sender and name", function()
    _G.apTrapLink.enabled = true
    sim.startRun(true)
    sim.netEvent("trap", { sender = "Axel", name = "Bomb Trap" })
    sim.tick(1)
    check(sim.logged("trap from Axel: 'Bomb Trap'"),
        "the trap is named, and so is its sender")
end)

test("network: the shared pool distinguishes what we get from what it holds", function()
    _G.apEnergyLink.enabled = true
    sim.startRun(true)
    local before = sim.player.fuel_count

    sim.netEvent("energy", { name = "EnergyLink1", value = 7000000, index = -1 })
    sim.tick(1)
    equals(sim.player.fuel_count, before, "a mere announcement doesn't give fuel")
    sim.clearLog()
    apEnergyLinkStatus()
    check(sim.logged("known pool=7.0 MJ"), "it updates what we know about the pool")

    sim.netEvent("energy", { name = "EnergyLink1", value = 0, index = 2500000 })
    sim.tick(1)
    equals(sim.player.fuel_count, before + 2, "a withdrawal, though, gives fuel")
end)

test("network: asking an empty shared pool tells the player instead of staying silent", function()
    _G.apEnergyLink.enabled = true
    sim.startRun(true)
    local before = sim.player.fuel_count
    sim.clearLog()
    _G.apEnergyLinkState.pendingRequest = 2000000
    sim.netEvent("energy", { name = "EnergyLink1", value = 0, index = 0 })
    sim.tick(1)
    equals(sim.player.fuel_count, before, "no fuel")
    check(shownKey("energylink.empty"), "and the player reads that the pool is dry")
end)

test("changing seed resets the tables cleanly, without mixing two runs", function()
    sim.startRun(true)
    applySeed({ loc = { ["old:1"] = "Old location" },
                items = { ["Old item"] = { k = "filler", res = "scrap", n = 5 } } })
    equals(apLocationNameFor("old:1"), "Old location", "the first seed is in place")

    applySeed({ loc = { ["new:1"] = "New location" },
                items = { ["New item"] = { k = "filler", res = "fuel", n = 2 } } })
    equals(apLocationNameFor("old:1"), nil, "the old location is gone")
    equals(apLocationNameFor("new:1"), "New location", "the new one is there")

    sim.clearLog()
    equals(apReceiveItem("Old item", "Nina"), false, "the old item is no longer recognized")
    check(sim.logged("without descriptor"), "and the mod says so")
end)

test("changing slot within the SAME multiworld also wipes the past", function()
    sim.startRun(true)
    apApplySlotData({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = { ["a:1"] = "Location A" }, seed_hash = "MEME_HASH",
    }, "Navigator")
    apSendCheck("a:1", "first slot")
    equals(apCheckCount().sent, 1, "a check is made on the first slot")

    apApplySlotData({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = { ["a:1"] = "Location A" }, seed_hash = "MEME_HASH",
    }, "Nina")
    equals(apCheckCount().sent, 0, "the second slot starts from zero")
    check(sim.logged("seed change"), "and the log says why")
end)

test("load: three hundred items received at once all arrive", function()
    sim.startRun(true)
    local before = sim.player.currentScrap
    for index = 1, 300 do
        apQueueItem({ kind = "filler", res = "scrap", n = 1,
                      display = "20 Scrap", sender = "Nina" })
    end
    equals(#_G.apFillerPendingForTesting(), 300, "all three hundred are queued")

    drain(2)
    equals(#_G.apFillerPendingForTesting(), 0, "and the queue empties entirely")
    equals(sim.player.currentScrap, before + 300, "each item produced its effect")
    equals(sim.errors, 0, "no error")
end)

test("load: a full queue doesn't drain mid-combat", function()
    sim.startRun(true)
    sim.enemy = sim.makeShip(1)
    for index = 1, 300 do
        apQueueItem({ kind = "filler", res = "scrap", n = 1 })
    end
    drain(3)
    equals(#_G.apFillerPendingForTesting(), 300, "nothing is delivered during combat")

    sim.enemy = nil
    drain(2)
    equals(#_G.apFillerPendingForTesting(), 0, "and everything goes out once combat is over")
end)

test("load: the dashboard holds up with sixty shop slots", function()
    sim.startRun(true)
    _G.apShopSlotCount = 60
    local locations = {}
    for slot = 1, 60 do
        locations["shop:" .. slot] = "Archipelago Shop " .. slot
    end
    applySeed({ loc = locations })

    apToggleHud()
    for _ = 1, 30 do
        sim.renderGui()
    end
    equals(sim.errors, 0, "thirty frames without error")
    equals(#apNextLeads(3), 3, "three hints, not sixty")
    apToggleHud()
end)

test("network: sends go through the C++ module when it's there", function()
    sim.startRun(true)
    connectNow()
    sim.net.calls = {}

    check(apNetSendGoal(), "the goal goes out")
    equals(sim.netCalls("SendGoal"), 1, "once")
    check(apNetSendTrap("Fire Trap"), "the trap goes out")
    equals(sim.netCalls("SendTrap"), 1, "once too")
    check(apNetSendDeath("hull destroyed"), "the death goes out")
    equals(sim.netCalls("SendDeath"), 1, "once as well")
end)

test("network: offline, sends return false without trying anything", function()
    sim.startRun(true)
    apNetDisconnect()
    sim.net.calls = {}
    equals(apNetSendGoal(), false, "the goal doesn't go out")
    equals(apNetSendTrap("Fire Trap"), false, "neither does the trap")
    equals(sim.netCalls("SendGoal") + sim.netCalls("SendTrap"), 0, "and nothing was attempted")
end)

test("network: without the C++ module, nothing crashes and the mod stays playable", function()
    sim.startRun(true)
    sim.net.present = false
    equals(apNetConnect("ws://localhost:38281", "Navigator", ""), false,
           "the connection fails cleanly")
    equals(apNetSendCheck("Archipelago Shop 1"), false, "and sends return false")
    seconds(10)
    equals(sim.errors, 0, "no error reported to the engine")
    sim.net.present = true
end)

local DEMO = {
    { slot = "Navigator", item = "Burst Laser Mark II", sphere = 2, kind = "progression",
      location = "PLAYER_SHIP_HARD:sector:3", cost = 45 },
    { slot = "Berserker", item = "20 Scrap", sphere = 1, kind = "filler",
      location = "PLAYER_SHIP_HARD:sector:4", cost = 20 },
}

test("a gift shows who it's meant for", function()
    apShopGiftsConfigure(DEMO)
    local desc = sim.rarityFor("AP_GIFT_2", 0)
    equals(desc.title.data, "Package for Berserker", "the title says what it is and for whom")
    check(desc.title.isLiteral, "and it's literal, otherwise FTL would show it empty")
    equals(desc.shortTitle.data, "Berserker", "and the box shows the recipient, not 'AP'")
end)

test("a package addressed to the player themselves says so in plain words", function()
    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {} }, "Navigator")
    apShopGiftsConfigure(DEMO)
    local desc = sim.rarityFor("AP_GIFT_1", 0)
    equals(desc.title.data, apT("shop.slot.title.self"),
        "paying for your own item without knowing it is where you lose the player")
    equals(desc.shortTitle.data, apT("shop.slot.self.short"),
        "and the box shouts it, it doesn't settle for the slot name")
end)

test("a slot name that's too long is truncated rather than overflowing", function()
    apShopGiftsConfigure({ { slot = "APlayerWithAnEndlessName", item = "X" } })
    local short = sim.rarityFor("AP_GIFT_1", 0).shortTitle.data
    check(#short <= 12, "truncated to 12 characters (got " .. #short .. ")")
    check(short:sub(1, 6) == "APlaye", "the start of the name stays readable")
end)

test("the details give the item, the sphere and the type", function()
    apShopGiftsConfigure(DEMO)
    local text = sim.rarityFor("AP_GIFT_1", 0).description.data
    check(text:find("Burst Laser Mark II", 1, true), "the item is named")
    check(text:find("Sphere 2", 1, true), "the sphere is there")
    check(text:find("progression", 1, true), "so is the type, lowercase within the sentence")
    check(text:find(" - ", 1, true) == nil,
        "and the details are separated by a comma, not a dash: " .. text)
end)

test("the price comes from the server", function()
    apShopGiftsConfigure(DEMO)
    equals(sim.rarityFor("AP_GIFT_1", 0).cost, 45, "first gift's price")
    equals(sim.rarityFor("AP_GIFT_2", 0).cost, 20, "second one's price")
end)

test("a slot with no gift doesn't show the raw template", function()
    apShopGiftsConfigure(DEMO)
    local desc = sim.rarityFor("AP_GIFT_3", 0)
    equals(desc.title.data, apT("shop.slot.empty.title"), "the third one announces it's empty")
    check(not desc.description.data:find("Sphere", 1, true), "and shows no detail")
end)

test("with no seed loaded, the shop says we're offline - not that it's exhausted", function()
    apShopGiftsConfigure({})
    apApplyShopGifts()

    local desc = sim.rarityFor("AP_GIFT_1", 0)
    equals(desc.shortTitle.data, apT("shop.slot.noseed.short"), "the box states the real status")
    check(desc.description.data:find("Archipelago", 1, true) ~= nil,
        "and the tooltip explains you need to connect to a multiworld")
    equals(desc.cost, 0, "and it costs nothing: there's nothing behind it")
end)

test("a package already sent elsewhere doesn't come back in the shop", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2" } })
    apAdoptCheckedLocations({ "Archipelago Shop 1" })

    apShopGiftsConfigure({
        { slot = "Nina", item = "Progressive Shields", location = "shop:1", cost = 30 },
        { slot = "Axel", item = "20 Scrap", location = "shop:2", cost = 20 },
    })
    apApplyShopGifts()

    local first = sim.rarityFor("AP_GIFT_1", 0)
    check(first.description.data:find("Progressive Shields", 1, true) == nil,
        "the server already has it: offering it again would be false hope")
    check(first.description.data:find("20 Scrap", 1, true) ~= nil,
        "the first slot shows the one that's genuinely still to be sent")
end)

test("an empty slot says on the box that it's empty", function()
    apShopGiftsConfigure(DEMO)
    apApplyShopGifts()

    local desc = sim.rarityFor("AP_GIFT_3", 0)
    equals(desc.title.data, apT("shop.slot.empty.title"),
        "the box's title says so before the click, not after")
    equals(desc.cost, 0, "and emptiness isn't charged for")
end)

test("an empty slot next to full ones does say the queue is exhausted", function()
    apShopGiftsConfigure(DEMO)
    apApplyShopGifts()

    equals(sim.rarityFor("AP_GIFT_3", 0).shortTitle.data, apT("shop.slot.empty.short"),
        "the third slot is empty, not disconnected")
end)

test("buying a gift sends the check and removes the object", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    local sent = {}
    local restore_apSendCheck = stub("apSendCheck", function(key) sent[#sent + 1] = key end)

    sim.buy("AP_GIFT_1")
    sim.tick(60)

    equals(#sent, 1, "a check went out")
    equals(sent[1], "PLAYER_SHIP_HARD:sector:3", "the one for this gift")
    equals(sim.player:GetWeaponList():size(), 0, "and the object was removed from the ship")
    check(sim.shown("Burst Laser Mark II") and sim.shown("Navigator"),
          "the player sees where it's going")
    restore_apSendCheck()
end)

test("buying one of your own packages says it is yours, not that it goes to someone", function()
    sim.startRun(true)
    apShopGiftsConfigure({ { mine = true, item = "Missile Crate", location = "shop:1", kind = "filler" } })
    local restore = stub("apSendCheck", function() return true end)
    sim.clearLog()
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    restore()
    check(shownKey("shop.gift.sent.self", { item = "Missile Crate" }), "the player reads that it is theirs")
    check(not sim.shown(apT("gift.someone")), "and no 'someone' appears")
end)

test("a package bought in a run that does not count is refunded and stays on sale", function()
    applySeed({ loc = { ["shop:1"] = "Archipelago Shop 1" } })
    sim.startRun(true)
    apShopGiftsConfigure({ { slot = "Nina", item = "Seashell", location = "shop:1", kind = "filler", cost = 40 } })
    local restoreSend = stub("apSendCheck", function() return false end)
    local restoreSent = stub("apRunRefusal", function() return "seed" end)
    sim.player.currentScrap = 0
    sim.clearLog()
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    restoreSend()
    restoreSent()
    check(shownKey("shop.gift.not_counted", { price = "40" }), "the player reads why nothing went out")
    check(not shownKey("shop.gift.already_sent", { price = "40" }), "not that it was already sent")
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data, "Nina", "the package is still on the shelf")
end)

test("a silent apSendCheck doesn't make the send look like a duplicate", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    local restore_apSendCheck = stub("apSendCheck", function() end)
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    check(sim.shown("Burst Laser Mark II"), "the send is treated as successful")
    restore_apSendCheck()
end)

test("a purchased gift's slot goes back to neutral", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    equals(sim.rarityFor("AP_GIFT_1", 0).title.data, apT("shop.slot.empty.title"),
        "you can't buy the same gift twice")
end)

test("a freed-up slot takes in the next gift", function()
    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {} }, "Navigator")
    local three = {
        { slot = "Navigator", item = "Burst Laser Mark II", location = "loc:1", cost = 45 },
        { slot = "Berserker", item = "20 Scrap", location = "loc:2", cost = 20 },
        { slot = "Axel", item = "Zoltan Shield", location = "loc:3", cost = 70 },
        { slot = "Nina", item = "Halberd Beam", location = "loc:4", cost = 55 },
    }
    _G.apShopSlotCount = 4
    sim.startRun(true)
    apShopGiftsConfigure(three)
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data, apT("shop.slot.self.short"),
        "at first")

    local restore_apSendCheck = stub("apSendCheck", function() return true end)
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data, "Nina",
        "the fourth gift takes the first one's place")
    restore_apSendCheck()
end)

test("a large shop shows more packages per beacon", function()
    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {} }, "Navigator")
    local packages = {}
    for index = 1, 12 do
        packages[index] = { slot = "Nina", item = "Item " .. index, location = "loc:" .. index, cost = 20 }
    end
    for _, case in ipairs({ { 20, 1, 3 }, { 45, 2, 6 }, { 80, 3, 9 }, { 150, 4, 12 } }) do
        _G.apShopSlotCount = case[1]
        sim.startRun(true)
        apShopGiftsConfigure(packages)
        equals(Hyperspace.playerVariables.ap_shop_pages, case[2],
            case[1] .. " slots: the beacon loads the shop with " .. case[2] .. " page(s)")
        equals(sim.rarityFor("AP_GIFT_" .. case[3], 0).shortTitle.data, "Nina",
            "the last visible package is filled")
        if case[3] < 12 then
            check(sim.rarityFor("AP_GIFT_" .. (case[3] + 1), 0).shortTitle.data ~= "Nina",
                "and no package is hidden in a slot this shop doesn't have")
        end
    end
    _G.apShopSlotCount = nil
end)

test("a gift whose check already went out is refunded, and the slot empties", function()
    sim.startRun(true)
    apShopGiftsConfigure({
        { slot = "Berserker", item = "Seashell", location = "already:1", cost = 45 },
    })
    local before = sim.player.currentScrap
    local restore_apSendCheck = stub("apSendCheck", function() return false end)

    sim.buy("AP_GIFT_1")
    sim.tick(60)

    equals(sim.player.currentScrap, before + 45, "the price paid is refunded to the player")
    check(shownKey("shop.gift.already_sent"), "and they're told why")
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data,
        apT("shop.slot.empty.short"), "the slot empties, a dead gift isn't rebought")
    restore_apSendCheck()
end)

test("gifts don't change places before the player's eyes", function()
    local three = {
        { slot = "Navigator", item = "A", location = "stable:1", cost = 45 },
        { slot = "Berserker", item = "B", location = "stable:2", cost = 20 },
        { slot = "Axel", item = "C", location = "stable:3", cost = 70 },
        { slot = "Nina", item = "D", location = "stable:4", cost = 55 },
    }
    sim.startRun(true)
    apShopGiftsConfigure(three)
    local restore_apSendCheck = stub("apSendCheck", function() return true end)

    sim.buy("AP_GIFT_1")
    sim.tick(60)
    equals(sim.rarityFor("AP_GIFT_2", 0).shortTitle.data, "Berserker", "the second one hasn't moved")
    equals(sim.rarityFor("AP_GIFT_3", 0).shortTitle.data, "Axel", "neither has the third")
    restore_apSendCheck()
end)

test("after Save and Quit then Continue, the package left on the shelf keeps its box and sends its check", function()
    local two = {
        { slot = "Navigator", item = "A", location = "shop:49", cost = 45 },
        { slot = "Berserker", item = "B", location = "shop:50", cost = 45 },
    }
    sim.startRun(true)
    apShopGiftsConfigure(two)
    local sent = {}
    local restore_send = stub("apSendCheck", function(location) sent[#sent + 1] = location return true end)
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    equals(sent[1], "shop:49", "the first package went out")
    sim.player._weapons = {}

    -- FTL restarts: the module forgets what it sold, the server still knows shop:49 is checked.
    apShopGiftsForgetSeed()
    local restore_sent = stub("apCheckAlreadySent", function(key) return key == "shop:49" end)
    apShopGiftsConfigure(two)
    sim.startRun(false)
    sim.tick(2)
    equals(sim.rarityFor("AP_GIFT_2", 0).shortTitle.data, "Berserker",
        "the second box still holds the second package, as the saved store does")
    sim.buy("AP_GIFT_2")
    sim.tick(60)
    equals(sent[2], "shop:50", "and buying it sends its check, not nothing")
    restore_sent()
    restore_send()
end)

test("a Continue played offline first doesn't wipe the boxes saved with the run", function()
    local two = {
        { slot = "Navigator", item = "A", location = "shop:49", cost = 45 },
        { slot = "Berserker", item = "B", location = "shop:50", cost = 45 },
    }
    sim.startRun(true)
    apShopGiftsConfigure(two)
    local sent = {}
    local restore_send = stub("apSendCheck", function(location) sent[#sent + 1] = location return true end)
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    sim.player._weapons = {}

    -- FTL restarts and the player clicks CONTINUE before connecting: no package list yet.
    apShopGiftsForgetSeed()
    apShopGiftsConfigure({})
    sim.startRun(false)
    sim.tick(2)
    -- Save and Quit, connect, Continue again.
    local restore_sent = stub("apCheckAlreadySent", function(key) return key == "shop:49" end)
    apShopGiftsConfigure(two)
    sim.startRun(false)
    sim.tick(2)
    equals(sim.rarityFor("AP_GIFT_2", 0).shortTitle.data, "Berserker",
        "the second box still holds the second package")
    sim.buy("AP_GIFT_2")
    sim.tick(60)
    equals(sent[2], "shop:50", "and buying it sends its check")
    restore_sent()
    restore_send()
end)

test("when there's nothing left to offer, the slot refunds", function()
    sim.startRun(true)
    apShopGiftsConfigure({ { slot = "Navigator", item = "A", location = "solo:1", cost = 45 } })
    local restore_apSendCheck = stub("apSendCheck", function() return true end)
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    restore_apSendCheck()

    equals(sim.rarityFor("AP_GIFT_1", 0).title.data, apT("shop.slot.empty.title"),
        "it announces it's empty")
    sim.player.currentScrap = 0
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    equals(sim.player:GetWeaponList():size(), 0, "buying nothing doesn't leave a useless object")
end)

test("a gift bought into cargo is detected too", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    local sent = 0
    local restore_apSendCheck = stub("apSendCheck", function() sent = sent + 1 end)
    sim.cargo[#sim.cargo + 1] = "AP_GIFT_2"
    sim.tick(60)
    equals(sent, 1, "detected from cargo")
    restore_apSendCheck()
end)

test("slot_data says how many shop slots exist", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData({
        contract = 1, kinds = {}, kinds_required = {}, items = {},
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = 12 },
        links = {},
    })
    equals(_G.apShopSlotCount, 12, "the count is picked up")
    equals(#apShopSlotKeys(), 12, "and the keys to scout follow from it")
    equals(apShopSlotKeys()[1], "shop:1", "in the format the apworld expects")
end)

test("a seed with no shop scouts nothing", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData({
        contract = 1, kinds = {}, kinds_required = {}, items = {},
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = 0 },
        links = {},
    })
    equals(#apShopSlotKeys(), 0, "no key")
end)

test("scouted slots feed the shop", function()
    sim.startRun(true)
    apShopGiftsScouted({
        { slot = "Berserker", item = "Seashell", sphere = 2, kind = "progression",
          location = "shop:1", cost = 80 },
        { slot = "Axel", item = "Roll Fragment", sphere = 1, kind = "useful",
          location = "shop:2", cost = 50 },
    })
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data, "Berserker", "the first one is shown")
    check(sim.rarityFor("AP_GIFT_1", 0).description.data:find("Seashell", 1, true),
        "with the item it carries")
end)

local function connectWithShop(slots, offers)
    local loc = {}
    local names = {}
    for i = 1, slots do
        loc["shop:" .. i] = "Archipelago Shop " .. i
        names[i] = "Archipelago Shop " .. i
    end
    sim.startRun(true)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
        loc = loc,
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = slots,
                 offers = offers },
        links = {},
    } })
    sim.tick(1)
    return names
end

test("network: connecting requests the contents of the shop slots", function()
    local names = connectWithShop(3)
    equals(sim.netCalls("ScoutLocations"), 1, "a scout request went out")
    local request
    for _, call in ipairs(sim.net.calls) do
        if call[1] == "ScoutLocations" then request = call end
    end
    equals(request.count, 3, "with the three slots the seed declares")
    equals(#names, 3, "translated into Archipelago names, the only ones the server knows")
end)

test("network: a seed without a shop empties what solo left in it", function()
    _G.apShopGiftsConfigure({ { mine = true, item = "Progressive Engines", location = "shop:1" } }, "solo")
    equals(#_G.apShopGifts, 1, "solo mode stocked the shop")
    connectWithShop(0)
    equals(#_G.apShopGifts, 0, "the seed has no shop slot: nothing from solo is left on sale")
end)

test("shop place: a slot says which ship and sector sell it, as hints do", function()
    connectWithShop(14)
    sim.shipNames = sim.shipNames or {}
    sim.shipNames.PLAYER_SHIP_HARD, sim.shipNames.PLAYER_SHIP_CIRCLE = "The Kestrel", "The Torus"
    sim.shipClasses = { PLAYER_SHIP_HARD = "Kestrel Cruiser", PLAYER_SHIP_CIRCLE = "Engi Cruiser" }
    _G.apShopConfig.owners = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_CIRCLE" }
    _G.apShopConfig.per = "per_class"
    _G.apShopConfig.sectors = 7
    equals(apShopPlace("shop:1"), "Kestrel Cruiser, sector 1", "the first round of sectors is the first ship's")
    equals(apShopPlace("shop:9"), "Engi Cruiser, sector 2", "the second round is the next ship's")
    _G.apShopConfig.per = "per_layout"
    _G.apShopConfig.owners = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_HARD_2" }
    equals(apShopPlace("shop:8"), "Kestrel Cruiser B, sector 1", "per layout names the layout")
    _G.apShopConfig.owners, _G.apShopConfig.sectors = nil, nil
    equals(apShopPlace("shop:8"), nil, "sold everywhere: nothing to add")
    equals(apShopPlace("sector:2"), nil, "not a shop slot")
    sim.shipClasses = nil
end)

test("shop place: a hint on one of our shop slots says where to buy it", function()
    connectWithShop(14)
    sim.shipClasses = { PLAYER_SHIP_HARD = "Kestrel Cruiser" }
    _G.apShopConfig.owners, _G.apShopConfig.per, _G.apShopConfig.sectors = { "PLAYER_SHIP_HARD" }, "per_class", 7
    local text = apHintText({ item = "Seashell", receiver = "Berserker", finder = "Navigator",
                              location = "Archipelago Shop 3" })
    check(text:find("Archipelago Shop 3 (Kestrel Cruiser, sector 3)", 1, true), "the hint says where: " .. text)
    local theirs = apHintText({ item = "Laser", receiver = "Navigator", finder = "Berserker",
                                location = "Archipelago Shop 3" })
    check(not theirs:find("Kestrel", 1, true), "a slot of another world is not ours to place: " .. theirs)
    sim.shipClasses = nil
end)

test("network: a received scout fills the shop slot", function()
    connectWithShop(2)
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })
    sim.netEvent("scout", { name = "Archipelago Shop 2", sender = "Axel",
        extra = "Roll Fragment", value = 2 })
    sim.tick(1)
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data, "Berserker",
        "the player sees who the first gift goes to")
    check(sim.rarityFor("AP_GIFT_1", 0).description.data:find("Seashell", 1, true),
        "and what it contains")
    equals(_G.apShopGifts[1].location, "shop:1",
        "the Archipelago name is translated back into a check key, otherwise buying would send nothing")
end)

test("network: a shop scouted before the data packet is asked again, not left empty", function()
    connectWithShop(1)
    sim.netEvent("scout", { name = "Unknown", sender = "Berserker", extra = "Unknown", value = 1 })
    sim.tick(1)
    equals(sim.netCalls("ScoutLocations"), 1, "the first reply cannot be read")
    sim.tick(200)
    equals(sim.netCalls("ScoutLocations"), 2, "so the shop is scouted again a few seconds later")
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker", extra = "Seashell", value = 1 })
    sim.tick(1)
    equals(_G.apShopGifts[1] and _G.apShopGifts[1].location, "shop:1", "and the second reply fills it")
    sim.tick(400)
    equals(sim.netCalls("ScoutLocations"), 2, "nothing more is asked once it worked")
end)

test("network: a shop the module cannot scout yet (first connection to a seed) is asked again", function()
    local refusals = 2
    local scout = sim.net.client.ScoutLocations
    sim.net.client.ScoutLocations = function(self, names)
        if refusals > 0 then
            refusals = refusals - 1
            sim.net.calls[#sim.net.calls + 1] = { "ScoutLocations", count = 0 }
            return false
        end
        return scout(self, names)
    end
    connectWithShop(1)
    equals(sim.netCalls("ScoutLocations"), 1, "the module had no location names, nothing went out")
    sim.tick(200)
    equals(sim.netCalls("ScoutLocations"), 2, "asked again a few seconds later")
    sim.tick(200)
    equals(sim.netCalls("ScoutLocations"), 3, "and again until the module knows the names")
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker", extra = "Seashell", value = 1 })
    sim.tick(1)
    equals(_G.apShopGifts[1] and _G.apShopGifts[1].location, "shop:1", "the shop fills without restarting the game")
    sim.tick(400)
    equals(sim.netCalls("ScoutLocations"), 3, "nothing more is asked once it worked")
end)

test("network: a slow data package never leaves the shop empty for good, and the slot says it waits", function()
    local scout = sim.net.client.ScoutLocations
    local refusing = true
    sim.net.client.ScoutLocations = function(self, names)
        if refusing then
            sim.net.calls[#sim.net.calls + 1] = { "ScoutLocations", count = 0 }
            return false
        end
        return scout(self, names)
    end
    connectWithShop(1)
    sim.tick(200 * 25)
    local asked = sim.netCalls("ScoutLocations")
    check(asked > 20, "past the quick retries (" .. asked .. " asks)")
    check(apShopWaiting(), "the shop is still waiting")
    equals(apShopEmptyReason(), "waiting", "and its slots say so, not that all is sold")
    sim.tick(30 * 60 + 10)
    check(sim.netCalls("ScoutLocations") > asked, "it keeps asking, slowly")
    refusing = false
    sim.tick(30 * 60 + 10)
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker", extra = "Seashell", value = 1 })
    sim.tick(1)
    equals(_G.apShopGifts[1] and _G.apShopGifts[1].location, "shop:1", "and fills once the server knows")
    check(not apShopWaiting(), "then it no longer waits")
    sim.net.client.ScoutLocations = scout
end)

test("network: a shop that fails to configure doesn't cut the tick", function()
    connectWithShop(1)
    _G.apShopGiftsScouted = function() error("shop broken") end
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })

    local ok = pcall(sim.tick, 1)
    check(ok, "the error stays inside the network module, the tick continues")
    check(sim.logged("shop not configured"), "and it's written to the log, not swallowed")
end)

test("shop: a gift arriving after an empty slot is never free", function()
    connectWithShop(1)
    apShopGiftsConfigure({})
    equals(sim.rarityFor("AP_GIFT_1", 0).cost, 0, "the empty slot costs nothing")

    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })
    sim.tick(1)
    equals(sim.rarityFor("AP_GIFT_1", 0).cost, 70,
        "the progression gift gets a real price, without inheriting the empty slot's zero")
end)

test("shop: the price and sphere computed by the seed are displayed", function()
    connectWithShop(2, { ["shop:1"] = { price = 95, sphere = 4, kind = "progression" },
                         ["shop:2"] = { price = 20, sphere = 1, kind = "filler" } })
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })
    sim.netEvent("scout", { name = "Archipelago Shop 2", sender = "Axel",
        extra = "10 Points", value = 0 })
    sim.tick(1)
    equals(sim.rarityFor("AP_GIFT_1", 0).cost, 95, "the important object costs what the seed set")
    equals(sim.rarityFor("AP_GIFT_2", 0).cost, 20, "filler stays cheap")
    check(sim.rarityFor("AP_GIFT_1", 0).description.data:find(apT("shop.slot.sphere", { n = 4 }), 1, true),
        "the sphere is shown, even when the server doesn't give it in the scout")
end)

test("shop: with no price from the seed, importance sets the price", function()
    connectWithShop(3)
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "A", extra = "X", value = 1 })
    sim.netEvent("scout", { name = "Archipelago Shop 2", sender = "B", extra = "Y", value = 2 })
    sim.netEvent("scout", { name = "Archipelago Shop 3", sender = "C", extra = "Z", value = 0 })
    sim.tick(1)
    local prices = {}
    for i = 1, 3 do prices[i] = sim.rarityFor("AP_GIFT_" .. i, 0).cost end
    table.sort(prices)
    equals(table.concat(prices, ","), "10,30,70", "filler, useful, progression: cheapest to priciest")
end)

test("network: a scout's flags decide the announced type", function()
    connectWithShop(8)
    local expected = {
        [0] = "filler", [1] = "progression", [2] = "useful", [3] = "progression",
        [4] = "trap", [5] = "trap", [6] = "trap", [7] = "trap",
    }
    for flags = 0, 7 do
        sim.netEvent("scout", { name = "Archipelago Shop " .. (flags + 1),
            sender = "Nina", extra = "Item " .. flags, value = flags })
    end
    sim.tick(1)
    for flags = 0, 7 do
        equals(_G.apShopGifts[flags + 1].kind, expected[flags],
            "flags " .. flags .. " -> " .. expected[flags])
    end
end)

test("network: a scout doesn't invent a sphere", function()
    connectWithShop(1)
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })
    sim.tick(1)
    equals(_G.apShopGifts[1].sphere, nil, "no sphere is announced")
    check(not sim.rarityFor("AP_GIFT_1", 0).description.data:find("Sphere", 1, true),
        "and the slot doesn't show one")
end)

test("network: the batch of scouts is delivered only once", function()
    connectWithShop(1)
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })
    sim.tick(1)
    check(sim.logged("location(s) scouted from the server"), "the batch is delivered")
    sim.clearLog()
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    check(not sim.logged("location(s) scouted from the server"),
        "and a tick carrying a different event doesn't redeliver it")
end)

test("a deal announces its payoff and its risks", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    local desc = sim.rarityFor("AP_DEAL_1", 0)

    check(desc.title.data:find("scrap", 1, true), "the payoff is in the title")
    check(desc.shortTitle.data:find("+", 1, true), "and in the box, which is narrow")
    check(desc.description.data:find("fire", 1, true), "the possible traps are listed")
    check(desc.description.data:find("hull breach", 1, true), "all of them, not just the first")
    check(desc.description.data:find("two times out of three", 1, true),
        "and the odds of getting hit by one yourself")
    check(desc.description.data:find("next fight", 1, true), "and when it hits")
end)

test("a pact that turns on us waits for the next fight, not the quiet shop beacon", function()
    sim.reset()
    apShopGiftsConfigure(DEMO)
    _G.apTrapLink.enabled = false
    sim.startRun(true)
    sim.jumpArrive()
    sim.enemy = nil
    local hull = sim.player.ship.hullIntegrity.first
    local fuel = sim.player.fuel_count
    sim.clearLog()
    sim.sign("AP_DEAL_1")
    sim.sign("AP_DEAL_2")
    sim.sign("AP_DEAL_3")
    sim.tick(240)
    equals(apDealBacklashArmed(), 3, "without Trap Link, every pact comes back to us")
    check(not sim.logged("pact backlash struck"), "nothing strikes at the shop beacon")
    equals(sim.player.ship.hullIntegrity.first, hull, "the hull is untouched")
    equals(sim.player.fuel_count, fuel, "and so is the fuel")

    sim.enemy = sim.makeShip(1)
    sim.enemy._targetable.hostile = false
    sim.tick(240)
    equals(apDealBacklashArmed(), 3, "a ship that is not hostile is not a fight")

    sim.enemy._targetable.hostile = true
    sim.tick(240)
    equals(apDealBacklashArmed(), 1, "two strike in the first fight")
    check(sim.logged("pact backlash struck"), "the log says so")
    check(sim.shown(apT("deal.own_pact")), "the player is told it is their own pact")

    sim.jumpArrive()
    sim.tick(240)
    equals(apDealBacklashArmed(), 0, "the last one in the next fight")
    sim.enemy = nil
end)

test("signing a deal earns scrap", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    sim.player.currentScrap = 0
    sim.sign("AP_DEAL_1")
    sim.tick(60)
    check(sim.player.currentScrap > 0, "the scrap arrives (got: "
        .. sim.player.currentScrap .. ")")
    equals(sim.player:GetWeaponList():size(), 0, "and the object doesn't stay in cargo")
end)

test("a deal always produces a trap, here or elsewhere", function()
    apShopGiftsConfigure(DEMO)
    _G.apTrapLink.enabled = true
    local outward = 0
    _G.apNetSendTrap = function() outward = outward + 1 end

    local selfTraps, otherTraps = 0, 0
    for run = 1, 30 do
        sim.reset()
        apShopGiftsConfigure(DEMO)
        _G.apTrapLink.enabled = true
        sim.startRun(true)
        outward = 0
        sim.sign("AP_DEAL_2")
        sim.tick(60)
        if outward > 0 then
            otherTraps = otherTraps + 1
        else
            selfTraps = selfTraps + 1
        end
    end

    equals(selfTraps + otherTraps, 30, "every deal does have an effect")
    check(selfTraps > 0, "some backfire on us (" .. selfTraps .. "/30)")
    check(otherTraps > 0, "and most go out to others (" .. otherTraps .. "/30)")
    check(otherTraps > selfTraps, "a deal must stay tempting, so it mostly points outward")
    _G.apNetSendTrap = nil
end)

local function deadCrew()
    local dead = {}
    for i = 0, sim.player.vCrewList:size() - 1 do
        local member = sim.player.vCrewList[i]
        if member.bDead then dead[#dead + 1] = member:GetName() end
    end
    return dead
end

local function signWithLuck(blueprintName, luck)
    local random = math.random
    math.random = function(low, high) return luck == "worst" and (low or 1) or (high or low or 1) end
    sim.sign(blueprintName)
    sim.tick(60)
    math.random = random
end

test("blood pacts, on the second page, pay more and say what they can cost", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    local desc = sim.rarityFor("AP_DEAL_6", 0)
    equals(desc.title.data, apT("deal.blood.title", { scrap = 130 }), "the title says blood pact and its scrap")
    check(desc.description.data:find(apT("deal.blood.risk", { chance = 20 }), 1, true),
        "the risk to the crew and its odds are written")
    check(not sim.rarityFor("AP_DEAL_1", 0).description.data:find(apT("deal.blood.risk", { chance = 5 }), 1, true),
        "an ordinary deal says nothing of the sort")
end)

test("a blood pact can take a crew member for good, never the last one, and an ordinary deal never does", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    apNotifyResetForTesting()
    signWithLuck("AP_DEAL_4", "worst")
    local dead = deadCrew()
    equals(#dead, 1, "the blood price is paid by one crew member")
    check(sim.logged("the blood price is paid by"), "the log names it")
    local warned = false
    for _, toast in ipairs(apToastsForTesting()) do
        warned = warned or toast.text == apT("deal.blood.taken", { name = dead[1] })
    end
    check(warned, "and the player is told who")

    sim.reset()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    signWithLuck("AP_DEAL_6", "best")
    equals(#deadCrew(), 0, "with luck, nobody dies")

    sim.reset()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    signWithLuck("AP_DEAL_3", "worst")
    equals(#deadCrew(), 0, "an ordinary deal never kills, whatever the luck")

    sim.reset()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    sim.player.vCrewList[0].bDead = true
    sim.player.vCrewList[1].bDead = true
    signWithLuck("AP_DEAL_5", "worst")
    equals(#deadCrew(), 2, "the last crew member is spared: the pact does not end the run")
end)

test("an unknown blueprint is announced by its Archipelago name, not its id", function()
    sim.startRun(true)
    apLangResolve("fr")
    sim.clearLog()
    apQueueItem({ kind = "weapon", bp = "A_BLUEPRINT_THAT_DOES_NOT_EXIST",
                  display = "Progressive Cloaking" })
    sim.jumpArrive()
    sim.tick(60)
    if _G.apNotifyFlushForTesting then apNotifyFlushForTesting() end
    check(sim.shown("Progressive Cloaking"), "the player reads the name they know")
    check(not sim.shown("A_BLUEPRINT_THAT_DOES_NOT_EXIST"),
          "and not the engine's id")
    check(sim.logged("A_BLUEPRINT_THAT_DOES_NOT_EXIST"),
          "that the log, though, keeps to help find the cause")
    apLangResolve(nil)
end)

test("solo: pressing S a second time doesn't destroy the current run", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    if not apSoloStart() then return end

    apSendCheck("solo:one", "test")
    sim.jumpArrive()
    sim.tick(60)
    local received = _G.apSoloState.delivered
    check(received > 0, "an item was indeed received (" .. received .. ")")

    sim.clearLog()
    check(apSoloStart() == false, "the second press is refused")
    equals(_G.apSoloState.delivered, received, "and nothing is erased")
    check(shownKey("solo.already"), "the player learns where their run stands")

    check(apSoloStart(true) == true, "and an explicit restart is still possible")
    equals(_G.apSoloState.delivered, 0, "that one does start from zero")
    apSoloStop()
end)

test("solo: a received item doesn't have a made-up sender", function()
    sim.startRun(true)
    apForgetChecksForTesting()
    if apSoloStart() then
        apLangResolve("fr")
        sim.clearLog()
        apSendCheck("solo:test", "test")
        sim.jumpArrive()
        sim.tick(120)
        if _G.apNotifyFlushForTesting then apNotifyFlushForTesting() end
        check(not sim.shown(", de solo"), "no made-up sender")
        check(sim.shown("Reçu") or sim.shown("objets reçus"),
            "but the item is indeed announced, alone or in a batch")
        apSoloStop()
    end
    apLangResolve(nil)
end)

test("traplink: the counter only counts traps that actually went out", function()
    sim.startRun(true)
    _G.apTrapLink.enabled = true
    local previous = _G.apNetSendTrap

    _G.apNetSendTrap = function() return true end
    local sentCount = _G.apTrapLinkState.sent
    local unsentCount = _G.apTrapLinkState.unsent or 0
    apTrapLinkOnTrap({ kind = "trap", eff = "fire" })
    equals(_G.apTrapLinkState.sent, sentCount + 1, "a trap that went out is counted as sent")
    equals(_G.apTrapLinkState.unsent or 0, unsentCount, "and not as blocked")

    _G.apNetSendTrap = function() return false end
    sentCount = _G.apTrapLinkState.sent
    unsentCount = _G.apTrapLinkState.unsent or 0
    check(apTrapLinkOnTrap({ kind = "trap", eff = "breach" }) == false,
          "offline, the broadcast fails outright")
    equals(_G.apTrapLinkState.sent, sentCount, "nothing is counted as sent")
    equals(_G.apTrapLinkState.unsent or 0, unsentCount + 1, "and the block is counted separately")
    _G.apNetSendTrap = previous
end)

test("deathlink: a sent death is announced, so is one that stays here", function()
    sim.startRun(true)
    _G.apDeathLink.enabled = true
    local previous = _G.apNetSendDeath

    _G.apNetSendDeath = function() return true end
    sim.clearLog()
    check(apDeathLinkSend("test") == true, "the death goes out")
    check(shownKey("deathlink.sent"), "and it's said")
    check(not shownKey("deathlink.not_sent"), "without contradicting itself")

    sim.tick(60 * 60)
    _G.apNetSendDeath = function() return false end
    sim.clearLog()
    check(apDeathLinkSend("test") == false, "offline, the death doesn't go out")
    check(shownKey("deathlink.not_sent"), "and it's said plainly")
    check(not shownKey("deathlink.sent"), "a send that didn't happen isn't announced")
    _G.apNetSendDeath = previous
end)

test("offline, no deal promises someone else will pay", function()
    local previous = _G.apNetSendTrap
    local backfired, selfPaid = 0, 0
    for attempt = 1, 20 do
        sim.reset()
        apShopGiftsConfigure(DEMO)
        _G.apTrapLink.enabled = true
        sim.startRun(true)
        _G.apNetSendTrap = function() return false end
        sim.clearLog()
        sim.player.currentScrap = 0

        sim.sign("AP_DEAL_2")
        sim.tick(120)

        check(not shownKey("deal.other"),
              "attempt " .. attempt .. ": no promise of a payer that doesn't exist")
        if shownKey("deal.backfired") then backfired = backfired + 1 end
        if shownKey("deal.self") then selfPaid = selfPaid + 1 end
    end
    equals(backfired + selfPaid, 20, "every deal says what it does")
    check(backfired > 0, "and the backfire path is indeed alive (" .. backfired .. "/20)")
    _G.apNetSendTrap = previous
end)

test("online, a deal always promises someone else will pay", function()
    local previous = _G.apNetSendTrap
    local outward = 0
    for attempt = 1, 20 do
        sim.reset()
        apShopGiftsConfigure(DEMO)
        _G.apTrapLink.enabled = true
        sim.startRun(true)
        _G.apNetSendTrap = function() return true end
        _G.apTrapLinkState.partnerAge = 0
        sim.clearLog()

        sim.sign("AP_DEAL_2")
        sim.tick(120)
        check(not shownKey("deal.backfired"),
              "attempt " .. attempt .. ": nothing backfires when the trap went out")
        if shownKey("deal.other") then outward = outward + 1 end
    end
    check(outward > 0, "and most do go outward (" .. outward .. "/20)")
    _G.apNetSendTrap = previous
end)

test("alone on Trap Link, a deal's trap always hits the player", function()
    local previous = _G.apNetSendTrap
    local sends = 0
    for attempt = 1, 20 do
        sim.reset()
        apShopGiftsConfigure(DEMO)
        _G.apTrapLink.enabled = true
        _G.apTrapLinkState.partnerAge = nil
        sim.startRun(true)
        _G.apNetSendTrap = function() sends = sends + 1 return true end
        sim.clearLog()

        sim.sign("AP_DEAL_2")
        sim.tick(120)
        check(not shownKey("deal.other"), "attempt " .. attempt .. ": no trap seen from anyone else yet")
    end
    equals(sends, 0, "nothing goes out while no other slot showed up on the link")
    _G.apNetSendTrap = previous
end)

test("without Trap Link, a deal never sends a trap to the others", function()
    local previous = _G.apNetSendTrap
    local sends = 0
    for _ = 1, 20 do
        sim.reset()
        apShopGiftsConfigure(DEMO)
        _G.apTrapLink.enabled = false
        sim.startRun(true)
        _G.apNetSendTrap = function() sends = sends + 1 return true end
        sim.sign("AP_DEAL_2")
        sim.tick(120)
    end
    equals(sends, 0, "a slot that did not join Trap Link sends nothing")
    _G.apNetSendTrap = previous
end)

test("signing the same deal twice earns nothing more", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    sim.sign("AP_DEAL_3")
    sim.tick(60)
    local after = sim.player.currentScrap

    sim.sign("AP_DEAL_3")
    sim.tick(60)
    equals(sim.player.currentScrap, after, "no extra scrap")
    check(shownKey("deal.closed"), "and the player is told")
end)

test("a system given by an event is NOT removed", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.jumpArrive()
    sim.setStore(false)

    sim.constructSystem("cloaking", 0, 0)
    sim.tick(5)

    equals(#sim.player._removed, 0, "the system stays with the player")
    check(sim.logged("GIVEN by an event"), "and the mod says so")
end)

test("a store the beacon does not show (Multiverse store button): an allowed system, then a locked one", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.battery = 1
    _G.apInventory.systemCaps.drones = nil
    local blueprints = _G.apInventory.blueprints
    if blueprints then blueprints.battery, blueprints.drones = true, nil end
    sim.jumpArrive()
    sim.setStore(false)
    sim.player.currentScrap = 200
    sim.tick(1)
    sim.clearLog()

    sim.player.currentScrap = 165
    sim.constructSystem("battery", 0, 35)
    sim.tick(1)
    sim.player.currentScrap = 115
    sim.constructSystem("drones", 0, 50)
    sim.tick(5)

    equals(#sim.player._removed, 1, "only the locked system goes")
    check(sim.logged("PURCHASE REFUSED: drones"), "Drone Control was bought, so it is refused")
    equals(sim.player.currentScrap, 165, "and its 50 scrap come back")
    check(not sim.logged("GIVEN by an event"), "a paid system is never taken for an event's gift")
    _G.apInventory.systemCaps.battery = nil
    if blueprints then blueprints.battery = nil end
end)

test("a store opened by a choice of the beacon's event counts as a store", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.jumpArrive()
    sim.setStore(false)
    sim.tick(1)
    fire("PRE_CREATE_CHOICEBOX", { store = true, eventName = "STORE_LOAD_GENERIC", stuff = {} })
    sim.constructSystem("cloaking", 0, 0)
    sim.tick(5)
    equals(#sim.player._removed, 1, "even when the scrap did not move, a store purchase is refused")
end)

test("an Archipelago event sets its backdrop, even on a beacon already drawn", function()
    sim.startRun(true)
    equals(sim.decor.background, nil, "no backdrop before")

    sim.openChoiceBox("AP_EVT_ZOLTAN_TITHE")

    equals(sim.decor.background, "AP_BACKGROUND", "the purple sky is requested")
    equals(sim.decor.planet, "AP_PLANET", "and the six worlds in orbit with it")
    equals(sim.starMap.currentLoc.planetImage, "AP_PLANET",
        "the location retains its planet, otherwise FTL would redraw it on the next tick")
end)

test("an item arriving before the data packet isn't lost", function()
    sim.startRun(true)
    connectNow()
    applySeed({ items = { ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 } } })
    sim.clearLog()

    sim.netEvent("item", { name = "Unknown", sender = "", index = 0 })
    sim.tick(1)
    check(not sim.shown("Unknown"), "nothing is announced under apclientpp's fallback name")

    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
    check(sim.shown("20 Scrap"), "and the item comes back once the data packet is there")
    check(not shownKey("item.unknown", { name = "20 Scrap" }), "as a real item, not as an unknown one")
end)

test("an item from the server isn't announced under the word 'Server'", function()
    sim.startRun(true)
    connectNow()
    applySeed({ items = { ["50 Scrap"] = { k = "filler", res = "scrap", n = 50 } } })
    sim.clearLog()

    sim.netEvent("item", { name = "50 Scrap", sender = "", index = 5 })
    sim.tick(1)
    drain()

    check(shownKey("item.received.server"),
        "it has its own sentence, instead of a sender name slapped on")
    check(sim.shown("50 Scrap"), "and the item is indeed announced")
end)

test("a player named Server keeps their name on what they send", function()
    sim.startRun(true)
    connectNow()
    applySeed({ items = { ["50 Scrap"] = { k = "filler", res = "scrap", n = 50 } } })
    sim.clearLog()

    sim.netEvent("item", { name = "50 Scrap", sender = "Server", index = 5 })
    sim.tick(1)
    drain()

    check(sim.shown("Server"), "their name is the one they chose, the mod doesn't mistake it for the server")
    check(not shownKey("item.received.server"), "the object isn't mistaken for a gift from the server")
end)

test("the demo doesn't overwrite a real run's shop", function()
    sim.startRun(true)
    connectNow()
    apShopGiftsConfigure({ { slot = "Nina", item = "Reactor Power", sphere = 2, kind = "progression" } })

    local applied = apShopGiftsConfigure(DEMO, "demo")

    equals(applied, false, "the demo is refused as long as a server responds")
    equals(#_G.apShopGifts, 1, "the shop keeps what the server scouted")
    equals(_G.apShopGifts[1].slot, "Nina", "and the recipient stays the multiworld's")
end)

test("offline, the demo fills the shop", function()
    sim.startRun(true)
    apNetDisconnect()
    sim.tick(1)
    apShopGiftsConfigure({})

    local applied = apShopGiftsConfigure(DEMO, "demo")

    equals(applied, true, "with no server, the demo is the only thing to show")
    check(#_G.apShopGifts > 0, "and the shop fills up")
end)

test("the Archipelago shop arrives under the same sky as events", function()
    sim.startRun(true)
    equals(sim.decor.background, nil, "no backdrop before")

    sim.gameEvent("AP_STORE_EVENT")

    equals(sim.decor.background, "AP_BACKGROUND", "the purple sky, like for an event")
    equals(sim.decor.planet, "AP_PLANET", "and the six worlds in orbit")
    equals(sim.decor.x, 830, "placed at the same spot, otherwise the backdrop would jump between screens")

    sim.startRun(true)
    sim.openChoiceBox("AP_STORE_EVENT")
    equals(sim.decor.background, "AP_BACKGROUND",
        "also via the dialog box, depending on how FTL opens the shop")
end)

test("the Archipelago rosette always lands in the same spot", function()
    sim.startRun(true)
    sim.openChoiceBox("AP_EVT_ZOLTAN_TITHE")

    equals(sim.decor.x, 830, "the planet goes to the right: the player's ship holds the center")
    equals(sim.decor.y, 10, "and to the top: the event's dialog box covers the bottom")
    check(sim.decor.refreshed,
        "UpdatePlanetImage must be called: without it the screen keeps the cached image")
    equals(sim.starMap.currentLoc.planet.x, 830,
        "the location retains the position, otherwise the backdrop would jump when coming back to the beacon")
end)

test("the planet the beacon already shows isn't requested again - the game used to freeze there", function()
    sim.startRun(true)
    sim.starMap.currentLoc.planetImage = "AP_PLANET"
    sim.starMap.currentLoc.planet.w = 460

    sim.openChoiceBox("AP_EVT_ANOTHER_WORLD")

    equals(sim.decor.planetCalls, 0, "SwitchPlanet isn't called again: that's what used to freeze FTL")
    equals(sim.decor.x, 830, "the position is still enforced, that's all that was left to do")
end)

test("a beacon that doesn't have our planet yet receives it", function()
    sim.startRun(true)

    sim.openChoiceBox("AP_EVT_ANOTHER_WORLD")

    equals(sim.decor.planetCalls, 1, "a single call, and it happened")
    equals(sim.decor.planet, "AP_PLANET", "the rosette is placed")
end)

test("an event branch keeps its parent's backdrop", function()
    sim.startRun(true)
    sim.openChoiceBox("AP_EVT_ZOLTAN_TITHE_A")
    equals(sim.decor.planet, "AP_PLANET", "the branch carries the same backdrop")
end)

test("an FTL event keeps its own", function()
    sim.startRun(true)
    sim.openChoiceBox("STORE")
    equals(sim.decor.background, nil, "the mod doesn't touch events that aren't its own")
end)

test("a system on the ENEMY ship is ignored", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.jumpArrive()
    sim.setStore(true)

    sim.constructSystem("cloaking", 1, 90)
    sim.tick(5)

    equals(#sim.player._removed, 0, "the player's ship isn't touched")
    check(not sim.logged("PURCHASE REFUSED"), "and no refusal is announced")
end)

test("a shop purchase of a not-yet-unlocked system is refused and refunded", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.jumpArrive()
    sim.setStore(true)
    sim.player.currentScrap = 0

    sim.constructSystem("cloaking", 0, 90)
    sim.tick(5)

    equals(#sim.player._removed, 1, "the system is removed")
    equals(sim.player.currentScrap, 90, "and the scrap refunded, for the right amount")
    check(sim.logged("90 scrap refunded"), "the log states the real amount")
end)

test("a locked system bought right after continuing a run saved at a store is refused too", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.startRun(false)
    sim.setStore(true)
    sim.tick(2)
    sim.player.currentScrap = 0

    sim.constructSystem("cloaking", 0, 90)
    sim.tick(5)

    equals(#sim.player._removed, 1, "no jump yet, and still the system is removed")
    equals(sim.player.currentScrap, 90, "with the scrap refunded")
end)

test("a refund that didn't happen isn't announced", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.jumpArrive()
    sim.setStore(true)
    sim.clearLog()

    sim.constructSystem("cloaking", 0, 0)
    sim.tick(5)

    check(not shownKey("shop.gift.already_sent", { price = 0 }),
          "no promise of a zero refund")
end)

test("the energy link announces what it deposits in the player's language", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    sim.startRun(true)
    _G.apEnergyLink.enabled = true
    _G.apEnergyLink.depositFuelAbove = 5
    _G.apEnergyLink.depositScrapAbove = 100
    _G.apEnergyLink.depositScrapShare = 0.25
    sim.player.fuel_count = 15
    sim.player.currentScrap = 200
    local restore = stub("apNetEnergyLinkDeposit", function() end)
    apEnergyLinkContribute()
    restore()

    check(not sim.shown("fuel"), "no 'fuel' on screen")
    check(not sim.shown("scrap"), "no 'scrap' either")
    check(sim.shown("carburant"), "but fuel does appear, in French")
    check(sim.shown("ferraille"), "and so does scrap")

    _G.apEnergyLink.depositScrapAbove = 0
    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("a crew member with no name keeps a readable name in their language", function()
    sim.gameLanguage = "fr"
    apLangResolve(nil)
    sim.startRun(true)
    apDeathLinkConfigure({ enabled = true, trigger = "both", effect = "crew_member" })
    for i = 0, sim.player.vCrewList:size() - 1 do
        sim.player.vCrewList[i].GetName = function() return nil end
    end
    sim.clearLog()
    apDeathLinkReceive("Nina", "died")
    check(not sim.shown("a crew member"), "no English fallback on screen")
    _G.apDeathLink.effect = "major_incident"
    sim.gameLanguage = ""
    apLangResolve(nil)
end)

test("contract: a failed module configuration no longer goes unnoticed", function()
    sim.startRun(true)
    local previous = _G.apShopConfigure
    _G.apShopConfigure = function() error("shop broken") end
    sim.clearLog()

    local accepted = apApplySlotData({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
        seed_hash = 4242, shop = { mode = "off", slots = 3 },
    }, "Navigator")

    check(accepted ~= false, "the seed stays playable: items will still arrive")
    check(sim.logged("CONFIGURATION FAILED"), "the log names the module at fault")
    check(shownKey("contract.partial"), "and the player is warned that something won't work")
    _G.apShopConfigure = previous
end)

test("contract: a healthy seed triggers no warning", function()
    sim.startRun(true)
    sim.clearLog()
    apApplySlotData({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
        seed_hash = 4343, shop = { mode = "off", slots = 3 },
    }, "Navigator")
    check(not sim.logged("CONFIGURATION FAILED"), "nothing failed")
    check(not shownKey("contract.partial"), "and the player isn't warned for nothing")
end)

test("unlock: all ten ships and their twenty-eight layouts are covered", function()
    sim.reset()
    sim.unlocked = {}
    apUnlockAll()

    local ships, layouts = {}, 0
    for name in pairs(sim.unlocked) do
        layouts = layouts + 1
        ships[(name:gsub("_%d$", ""))] = true
    end
    local distinct = 0
    for _ in pairs(ships) do distinct = distinct + 1 end

    equals(distinct, 10, "FTL's ten ships")
    equals(layouts, 28, "and their twenty-eight layouts (the Lanius and Crystal have no C)")
end)

test("run end: all three links of the chain are exercised", function()
    sim.startRun(true)
    apDeathLinkConfigure({ enabled = true, trigger = "ship_destroyed" })
    apVictoriesResetForTesting()
    local deaths = _G.apDeathLinkState.sent
    local restore = stub("apNetSendDeath", function() return true end)
    sim.clearLog()

    apOnRunEnd("destroyed", "hull destroyed")

    check(sim.logged("RUN END"), "the base link was reached (runend.lua)")
    equals(_G.apDeathLinkState.sent, deaths + 1, "the DeathLink link did its part")
    restore()

    sim.startRun(true)
    apVictoriesResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel A victory" },
                goal = { kind = "victories", count = 1 } })
    restore = stub("apNetSendGoal", function() return true end)
    local before = apCheckCount().sent
    apOnRunEnd("victory", nil)
    check(apCheckCount().sent > before, "the checks.lua link sent the victory")
    restore()
end)

test("DeathLink off sends nothing", function()
    apDeathLinkConfigure({ enabled = false })
    sim.startRun(true)
    sim.clearLog()
    local before = _G.apDeathLinkState.sent
    apOnRunEnd("destroyed", "hull destroyed")
    equals(_G.apDeathLinkState.sent, before, "no death sent")
end)

test("the trigger setting decides what counts as a death", function()
    apDeathLinkConfigure({ enabled = true, trigger = "ship_destroyed" })
    sim.startRun(true)

    local before = _G.apDeathLinkState.sent
    apOnRunEnd("destroyed", "hull destroyed")
    equals(_G.apDeathLinkState.sent, before + 1, "ship_destroyed sends on destruction")

    apDeathLinkConfigure({ trigger = "crew_death" })
    apOnRunEnd("destroyed", "hull destroyed")
    equals(_G.apDeathLinkState.sent, before + 1,
        "crew_death alone does NOT send on ship destruction")
end)

test("crew_death: the last crew member, dying with the end screen, still sends one death", function()
    apDeathLinkConfigure({ enabled = true, trigger = "crew_death" })
    sim.startRun(true)
    sim.player.vCrewList = sim.vector({ sim.makeCrew("Ruwen", "human", 0) })
    sim.tick(60)
    local before = _G.apDeathLinkState.sent
    apOnRunEnd("crew", "no living crew left")
    equals(_G.apDeathLinkState.sent, before + 1, "one death for the last crew member")
    sim.tick(120)
    equals(_G.apDeathLinkState.sent, before + 1, "and only one")
    apDeathLinkConfigure({ enabled = false })
end)

test("winning is not dying", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both" })
    sim.startRun(true)
    local before = _G.apDeathLinkState.sent
    apOnRunEnd("victory", "flagship destroyed")
    apOnRunEnd("menu", "back to main menu")
    equals(_G.apDeathLinkState.sent, before, "neither victory nor quitting sends anything")
end)

test("a victory whose ship isn't recognized tells the player", function()
    sim.startRun(true)
    applySeed({ loc = {} })
    local original = sim.player.myBlueprint.blueprintName
    sim.player.myBlueprint.blueprintName = ""
    sim.clearLog()

    apOnRunEnd("victory", nil)

    check(shownKey("check.victory.unknown_ship"), "the player knows there's something to say")
    check(sim.logged("victory detected but unknown ship"), "and the log says what")
    sim.player.myBlueprint.blueprintName = original
end)

test("death link ship_kill: the ship is destroyed, and its loss sends no death back", function()
    apDeathLinkConfigure({ enabled = true, effect = "ship_kill", trigger = "both" })
    sim.startRun(true)
    sim.tick(5)
    sim.net.calls = {}
    sim.netEvent("death", { sender = "Nina", name = "fell" })
    sim.tick(1)
    equals(sim.player.ship.hullIntegrity.first, 0, "the hull is gone")
    check(shownKey("deathlink.received", { who = "Nina", effect = apT("deathlink.effect.ship_kill") }),
        "the player is told why")
    sim.tick(60)
    equals(sim.netCalls("SendDeath"), 0, "the lost run does not bounce the death back")
    sim.player = sim.makeShip(0)
    apDeathLinkConfigure({ enabled = true, effect = "hull_damage", trigger = "both" })
end)

test("quitting a run to the menu is a run end, not a death", function()
    apDeathLinkConfigure({ enabled = true, effect = "hull_damage", trigger = "both" })
    sim.startRun(true)
    applySeed({ loc = {} })
    sim.tick(20)
    sim.net.calls = {}
    sim.clearLog()

    sim.started = false
    sim.tick(20)

    check(sim.logged("RUN END: menu"), "the run end is announced, with its cause")
    equals(sim.netCalls("SendDeath"), 0, "and no death goes out over the link")
    equals(sim.netCalls("SendGoal"), 0, "quitting is not winning")

    sim.clearLog()
    sim.tick(20)
    check(not sim.logged("RUN END"), "and it's announced only once")
    sim.started = true
end)

test("a major incident never breaches life support: no suffocation, no DeathLink sent back (Windows, 11/11)", function()
    apDeathLinkConfigure({ enabled = true, effect = "major_incident" })
    sim.startRun(true)
    local oxygen
    for i = 0, sim.player.vSystemList:size() - 1 do
        local system = sim.player.vSystemList[i]
        if system.name == "oxygen" then oxygen = system end
    end
    for _ = 1, 40 do
        local before = oxygen.healthState.first
        apDeathLinkReceive("Berserker", "died")
        equals(oxygen.healthState.first, before, "the oxygen system is never the one hit")
        oxygen.healthState.first = 2
    end
    check(not sim.shown(apT("deathlink.effect.major", { system = apSystemLabel("oxygen") })),
        "and never named as the incident's room")
end)

test("a DeathLink with nothing left to break says so, instead of staying silent", function()
    apDeathLinkConfigure({ enabled = true, effect = "major_incident" })
    sim.startRun(true)
    for i = 0, sim.player.vSystemList:size() - 1 do
        sim.player.vSystemList[i].healthState.first = 0
    end
    sim.player.ship.hullIntegrity.first = 1
    for i = 1, sim.player.vCrewList:size() - 1 do
        sim.player.vCrewList[i].bDead = true
    end
    local restore_apRandomRoomId = stub("apRandomRoomId", function() return nil end)
    sim.clearLog()

    apDeathLinkReceive("Berserker", "died")
    restore_apRandomRoomId()

    check(shownKey("deathlink.fizzled"), "the player knows the death did arrive")
    check(sim.logged("no effect applicable"), "and the log says why it did nothing")

end)

test("a disabled link does nothing, and that's the player's setting", function()
    sim.startRun(true)
    apDeathLinkConfigure({ enabled = false, effect = "hull_damage" })
    _G.apTrapLink.enabled = false
    _G.apEnergyLink.enabled = false
    local hull = sim.player.ship.hullIntegrity.first
    local queued = #_G.apFillerPendingForTesting()
    sim.clearLog()

    check(apDeathLinkReceive("Nina", "hull breach") == false, "the received death is refused")
    equals(sim.player.ship.hullIntegrity.first, hull, "and the hull hasn't moved")
    check(apTrapLinkReceive("Axel", "Bomb Trap") == false, "the received trap is refused")
    equals(#_G.apFillerPendingForTesting(), queued, "and nothing enters the delivery queue")
    check(apEnergyLinkRequestFuel(2) == false, "the fuel request is refused")
    equals(sim.netCalls("EnergyLinkRequest"), 0, "and nothing goes out to the server")
end)

test("'both' is the default and covers both kinds of death", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both" })
    sim.startRun(true)
    sim.tick(30)
    local before = _G.apDeathLinkState.sent

    apOnRunEnd("destroyed", "hull destroyed")
    equals(_G.apDeathLinkState.sent, before + 1, "destruction counts")

    apDeathLinkConfigure({ graceSeconds = 0 })
    sim.tick(60 * 11)
    sim.player.vCrewList[0].bDead = true
    sim.tick(30)
    equals(_G.apDeathLinkState.sent, before + 2, "so does a crew member's death")
end)

test("a crew member dismissed from the crew screen sends no DeathLink, one who dies does", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", graceSeconds = 0 })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.startRun(true)
    sim.player:AddCrewMemberFromString("Vex", "human", false, 0, false, false)
    sim.tick(60)
    sim.renderTab("crew")
    local fired = sim.player.vCrewList[0]
    fired.health.first = 0
    fired.bDead = true
    sim.tick(60)
    table.remove(sim.player.vCrewList._store, 1)
    sim.tick(60)
    equals(sent, 0, "dismissed on the crew screen: the player's choice")

    sim.tick(60 * 11)
    local dying = sim.player.vCrewList[0]
    dying.health.first = 0
    sim.tick(60)
    table.remove(sim.player.vCrewList._store, 1)
    sim.tick(60)
    equals(sent, 1, "a death lies at zero health for a moment first: it counts")

    sim.tick(60 * 11)
    sim.renderTab("upgrades")
    local bitten = sim.player.vCrewList[0]
    bitten.health.first = 0
    bitten.bDead = true
    sim.tick(60)
    restore()
    equals(sent, 2, "killed at once by an event, away from the crew screen: still a death")
end)

test("renaming a crew member sends no DeathLink", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", graceSeconds = 0 })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.startRun(true)
    sim.tick(60)
    sim.player.vCrewList[0]._name = "Captain Kat"
    sim.tick(60)
    restore()
    equals(sent, 0, "the same crew member under a new name is not a death")
end)

test("a repair or boarding drone that goes away sends no DeathLink", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", graceSeconds = 0 })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.startRun(true)
    local drone = sim.player:AddCrewMemberFromString("Repair Drone", "repair", false, 0, false, false)
    drone.IsDrone = function() return true end
    sim.tick(60)
    table.remove(sim.player.vCrewList._store)
    sim.tick(60)
    restore()
    equals(sent, 0, "a drone switched off or shot down is not a crew member lost")
end)

test("the major incident breaks a system room, without touching the hull", function()
    apDeathLinkConfigure({ enabled = true, effect = "major_incident" })
    sim.startRun(true)
    local hull = sim.player.ship.hullIntegrity.first

    apDeathLinkReceive("Berserker", "died")

    check(sim.player._breaches > 0, "a breach opened")
    check(#sim.player._fires > 0, "a fire started")
    equals(sim.player.ship.hullIntegrity.first, hull, "but the hull is intact")

    local damaged = false
    local systems = sim.player.vSystemList
    for i = 0, systems:size() - 1 do
        if systems[i].healthState.first < systems[i].healthState.second then
            damaged = true
        end
    end
    check(damaged, "and a system was damaged")
end)

test("the incident targets a room WITH A SYSTEM, not a corridor", function()
    apDeathLinkConfigure({ enabled = true, effect = "major_incident" })
    sim.startRun(true)
    apDeathLinkReceive("Berserker", "died")
    local roomsWithSystem = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true }
    for _, room in ipairs(sim.player._fires) do
        check(roomsWithSystem[room] == true, "the fire is in a room with a system (room "
            .. tostring(room) .. ")")
    end
end)

test("the incident never destroys a system completely", function()
    apDeathLinkConfigure({ enabled = true, effect = "major_incident" })
    sim.startRun(true)
    for _ = 1, 20 do
        apDeathLinkReceive("Berserker", "died")
    end
    local systems = sim.player.vSystemList
    for i = 0, systems:size() - 1 do
        check(systems[i].healthState.first >= 1,
            "system " .. tostring(systems[i].name) .. " keeps at least one point")
    end
end)

test("'varied' never rolls the major incident", function()
    apDeathLinkConfigure({ enabled = true, effect = "varied" })
    sim.startRun(true)
    for _ = 1, 40 do
        apDeathLinkReceive("Berserker", "died")
        sim.player.ship.hullIntegrity.first = 30
    end
    equals(sim.player._breaches, 0, "no breach, so no major incident")
end)

test("a fallback is always gentler than the requested effect", function()
    apDeathLinkConfigure({ enabled = true, effect = "crew_member" })
    sim.startRun(true)
    sim.player.vCrewList[1].bDead = true
    sim.player.vCrewList[2].bDead = true

    apDeathLinkReceive("Berserker", "died")
    equals(sim.player._breaches, 0, "no breach in a fallback")
end)

test("a received death can never destroy the ship", function()
    apDeathLinkConfigure({ enabled = true, effect = "hull_damage" })
    sim.startRun(true)
    sim.player.ship.hullIntegrity.first = 1

    for _ = 1, 20 do
        apDeathLinkReceive("Berserker", "ran into a wall")
    end
    check(sim.player.ship.hullIntegrity.first >= 1, "the hull never drops to zero")
    check(not sim.player.bDestroyed, "and the ship isn't destroyed")
end)

test("a received death never kills the last crew member", function()
    apDeathLinkConfigure({ enabled = true, effect = "crew_member" })
    sim.startRun(true)
    for _ = 1, 10 do
        apDeathLinkReceive("Berserker", "died")
    end
    check(crewCount() >= 1, "there is always someone left aboard (left: " .. crewCount() .. ")")
end)

test("a received death always produces a visible effect", function()
    apDeathLinkConfigure({ enabled = true, effect = "crew_member" })
    sim.startRun(true)
    sim.player.vCrewList[1].bDead = true
    sim.player.vCrewList[2].bDead = true
    sim.clearLog()
    apDeathLinkReceive("Berserker", "died")
    check(sim.logged("death received from Berserker"), "a fallback effect was indeed applied")
end)

test("receiving a death doesn't send one back: no loop", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", effect = "hull_damage",
                           graceSeconds = 15 })
    sim.startRun(true)
    apDeathLinkReceive("Berserker", "died")

    local before = _G.apDeathLinkState.sent
    apOnRunEnd("destroyed", "hull destroyed")
    equals(_G.apDeathLinkState.sent, before, "nothing is resent during the grace period")
    check(sim.logged("grace period"), "and the reason is logged")
end)

test("the grace period eventually expires", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", graceSeconds = 1 })
    sim.startRun(true)
    apDeathLinkReceive("Berserker", "died")
    sim.tick(120)
    local before = _G.apDeathLinkState.sent
    apOnRunEnd("destroyed", "hull destroyed")
    equals(_G.apDeathLinkState.sent, before + 1, "once the delay is past, it sends again")
end)

test("a death received outside a run is ignored, not queued", function()
    apDeathLinkConfigure({ enabled = true, effect = "hull_damage" })
    sim.started = false
    sim.clearLog()
    local hull = sim.player.ship.hullIntegrity.first
    apDeathLinkReceive("Berserker", "died")
    equals(sim.player.ship.hullIntegrity.first, hull, "the ship isn't touched")
    check(sim.logged("outside a run"), "and it's said")
end)

test("losing a crew member sends a death", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both" })
    sim.startRun(true)
    sim.tick(30)
    local before = _G.apDeathLinkState.sent

    sim.player.vCrewList[0].bDead = true
    sim.tick(30)
    equals(_G.apDeathLinkState.sent, before + 1, "a single crew member's death is enough")
end)

test("a crew member gone boarding doesn't count as a death", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both" })
    sim.startRun(true)
    sim.tick(30)
    local before = _G.apDeathLinkState.sent

    local boarder = sim.player.vCrewList[0]
    table.remove(sim.player.vCrewList._store, 1)
    sim.enemy = sim.makeShip(1)
    boarder.currentShipId = 1
    sim.enemy.vCrewList:push_back(boarder)

    sim.tick(30)
    equals(_G.apDeathLinkState.sent, before, "no death sent for a boarding")
end)

test("EnergyLink off touches nothing", function()
    apEnergyLinkConfigure({ enabled = false })
    sim.startRun(true)
    sim.player.fuel_count = 30
    sim.jumpArrive()
    equals(sim.player.fuel_count, 30, "fuel isn't taken")
end)

test("surplus fuel goes into the shared pool", function()
    apEnergyLinkConfigure({ enabled = true, depositFuelAbove = 20 })
    sim.startRun(true)
    connectNow()
    sim.player.fuel_count = 26
    sim.jumpArrive()
    equals(sim.player.fuel_count, 20, "only the surplus is given")
    check(_G.apEnergyLinkState.deposited > 0, "and it arrives in the pool")
end)

test("the deposit loses 25%, like in Factorio", function()
    apEnergyLinkConfigure({ enabled = true, depositFuelAbove = 20 })
    sim.startRun(true)
    connectNow()
    _G.apEnergyLinkState.deposited = 0
    sim.player.fuel_count = 24
    sim.jumpArrive()
    equals(_G.apEnergyLinkState.deposited, 3000000, "a quarter is lost on deposit")
end)

test("energy: a deposit refused by the server credits nothing, and keeps the fuel", function()
    apEnergyLinkConfigure({ enabled = true, depositFuelAbove = 20 })
    sim.startRun(true)
    _G.apEnergyLinkState.deposited = 0
    sim.player.fuel_count = 26
    sim.jumpArrive()

    equals(_G.apEnergyLinkState.deposited, 0, "nothing is credited")
    equals(sim.player.fuel_count, 26, "and the fuel stays aboard, it doesn't evaporate")
end)

test("nothing is given when there's no surplus", function()
    apEnergyLinkConfigure({ enabled = true, depositFuelAbove = 20 })
    sim.startRun(true)
    sim.player.fuel_count = 5
    _G.apEnergyLinkState.deposited = 0
    sim.jumpArrive()
    equals(sim.player.fuel_count, 5, "the fuel stays with the player")
    equals(_G.apEnergyLinkState.deposited, 0, "nothing is deposited")
end)

test("a failed deposit doesn't cost the player fuel", function()
    apEnergyLinkConfigure({ enabled = true, depositFuelAbove = 20 })
    sim.startRun(true)
    sim.player.fuel_count = 26
    _G.apNetEnergyLinkDeposit = function() error("network down") end
    sim.jumpArrive()
    equals(sim.player.fuel_count, 26, "the fuel stays aboard")
    _G.apNetEnergyLinkDeposit = nil
end)

test("granted fuel arrives on the ship", function()
    apEnergyLinkConfigure({ enabled = true })
    sim.startRun(true)
    sim.player.fuel_count = 1
    apEnergyLinkGranted(2000000)
    equals(sim.player.fuel_count, 3, "two units received")
    check(shownKey("energylink.received", { n = 2 }), "and the player sees it")
end)

test("a remainder too small for one unit goes back into the shared pot", function()
    apEnergyLinkConfigure({ enabled = true })
    sim.startRun(true)
    sim.player.fuel_count = 1
    _G.apEnergyLinkState.deposited = 0
    local returned = 0
    local restore = stub("apNetEnergyLinkDeposit", function(joules) returned = returned + joules; return true end)
    apEnergyLinkGranted(400000)
    restore()
    equals(sim.player.fuel_count, 1, "no unit is given")
    check(returned > 0, "and the remainder goes back to the server instead of being lost")
end)

test("an empty pool is told to the player, not passed over in silence", function()
    apEnergyLinkConfigure({ enabled = true })
    sim.startRun(true)
    sim.clearLog()
    apEnergyLinkGranted(0)
    check(shownKey("energylink.empty"), "the player knows the pool is empty")
end)

test("only one request per beacon", function()
    apEnergyLinkConfigure({ enabled = true, withdrawFuelBelow = 3, withdrawFuelAmount = 2 })
    sim.startRun(true)
    sim.player.fuel_count = 1
    local calls = 0
    _G.apNetEnergyLinkRequest = function() calls = calls + 1 end

    sim.jumpArrive()
    sim.tick(300)
    equals(calls, 1, "a single request for this beacon")

    sim.jumpArrive()
    equals(calls, 2, "the next beacon reopens the right to ask")
    _G.apNetEnergyLinkRequest = nil
end)

test("nothing is requested when fuel is comfortable", function()
    apEnergyLinkConfigure({ enabled = true, withdrawFuelBelow = 3 })
    sim.startRun(true)
    sim.player.fuel_count = 10
    local calls = 0
    _G.apNetEnergyLinkRequest = function() calls = calls + 1 end
    sim.jumpArrive()
    equals(calls, 0, "no needless request")
    _G.apNetEnergyLinkRequest = nil
end)

test("goal: a victory below the requested difficulty doesn't count", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    applySeed({ goal = { kind = "victories", count = 1, difficulty = "hard" } })
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)

    sim.difficulty = 1
    apVictoryWith("PLAYER_SHIP_HARD")
    equals(sent, 0, "winning on normal doesn't fulfill a hard-difficulty goal")
    check(shownKey("goal.too_easy"), "and the player knows why")
    equals(apGoalProgress().done, 0, "the counter doesn't move")

    sim.difficulty = 2
    apVictoryWith("PLAYER_SHIP_HARD")
    equals(apGoalProgress().done, 1, "the same victory on hard, though, counts")
    equals(sent, 1, "and the goal goes out to the server")
    sim.difficulty = 0
    restore()
end)

test("goal: any two victories trigger the declaration", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 2 } })
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)

    sim.customAchievements = {}
    apVictoryWith("PLAYER_SHIP_HARD")
    equals(sent, 0, "a single victory isn't enough")
    equals(sim.customAchievements.ACH_AP_VICTORY, 0, "a counted victory earns the mod's Hyperspace achievement")
    equals(sim.customAchievements.ACH_AP_GOAL, nil, "the goal's one waits")
    apVictoryWith("PLAYER_SHIP_ROCK")
    equals(sent, 1, "the second one triggers the declaration")
    check(shownKey("goal.reached"), "and the player sees it")
    equals(sim.customAchievements.ACH_AP_GOAL, 0, "and earns the goal's achievement")

    apVictoryWith("PLAYER_SHIP_MANTIS")
    equals(sent, 1, "one more victory doesn't resend it")
    restore()
end)

test("seed: another seed wipes the previous one's checks, victories and goal", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    apForgetChecksForTesting()

    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
                      items = {}, loc = { ["a:1"] = "Location A" },
                      seed_hash = 111, goal = { kind = "victories", count = 1 } }, "Navigator")
    check(apSendCheck("a:1", "first seed"), "the first seed's check goes out")
    equals(apCheckCount().sent, 1, "it is counted")

    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
                      items = {}, loc = { ["a:1"] = "Location A" },
                      seed_hash = 222, goal = { kind = "victories", count = 1 } }, "Navigator")
    equals(apCheckCount().sent, 0, "the second seed starts from zero")
    check(apSendCheck("a:1", "second seed"), "and the same check goes out again for it")
end)

test("seed: items still queued don't carry into the next seed", function()
    sim.startRun(true)
    apFillerResetForTesting()
    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
                      items = {}, loc = {}, seed_hash = 444 }, "Navigator")
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    apQueueItem({ kind = "filler", res = "fuel", n = 5 })
    equals(#_G.apFillerPendingForTesting(), 2, "two items are waiting")

    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
                      items = {}, loc = {}, seed_hash = 555 }, "Navigator")
    equals(#_G.apFillerPendingForTesting(), 0, "the next seed starts with an empty queue")
    check(sim.logged("queued item(s) dropped"), "and the log says so")
end)

test("seed: gifts sold under the previous seed become available again", function()
    sim.startRun(true)
    apShopGiftsConfigure(DEMO)
    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
                      items = {}, loc = {}, seed_hash = 666 }, "Navigator")
    sim.sign("AP_GIFT_1")
    sim.tick(60)

    sim.clearLog()
    apApplySlotData({ contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
                      items = {}, loc = {}, seed_hash = 777 }, "Navigator")
    check(sim.logged("gifts and deals become available again"),
          "the new seed starts with gifts available")
end)

test("seed: EVERYTHING belonging to a seed starts from zero with the next one", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    apForgetChecksForTesting()
    apFillerResetForTesting()
    apShopGiftsConfigure(DEMO)

    local seedA = { contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
                    loc = { ["a:1"] = "Location A" }, seed_hash = 888,
                    goal = { kind = "victories", count = 1 } }
    apApplySlotData(seedA, "Navigator")

    apSendCheck("a:1", "seed A")
    local restore = stub("apNetSendGoal", function() return true end)
    apVictoryWith("PLAYER_SHIP_HARD")
    restore()
    apQueueItem({ kind = "filler", res = "scrap", n = 20 })
    sim.sign("AP_GIFT_1")
    sim.tick(30)

    check(apCheckCount().sent > 0, "seed A did leave traces")

    local seedB = { contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
                    loc = { ["a:1"] = "Location A" }, seed_hash = 999,
                    goal = { kind = "victories", count = 1 } }
    sim.clearLog()
    apApplySlotData(seedB, "Navigator")

    equals(apCheckCount().sent, 0, "no inherited check")
    equals(apPendingCheckCount(), 0, "no inherited pending check")
    equals(#_G.apFillerPendingForTesting(), 0, "no inherited queued item")
    check(sim.logged("gifts and deals become available again"), "the gifts are given back")
    check(apSendCheck("a:1", "seed B"), "and the same check can go out again for seed B")

    local sent = 0
    restore = stub("apNetSendGoal", function() sent = sent + 1 return true end)
    apVictoryWith("PLAYER_SHIP_HARD")
    equals(sent, 1, "and its victory is declared")
    restore()
end)

test("seed: a mere reconnect wipes nothing, especially not offline checks", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    apForgetChecksForTesting()

    local seed = { contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, items = {},
                   loc = { ["a:1"] = "Location A", ["a:2"] = "Location B" }, seed_hash = 333 }
    apApplySlotData(seed, "Navigator")
    apSendCheck("a:1", "before the drop")
    local done = apCheckCount().sent

    apApplySlotData(seed, "Navigator")
    equals(apCheckCount().sent, done, "nothing is erased")

    apApplySlotData(seed, nil)
    equals(apCheckCount().sent, done, "a missing piece of information isn't a difference")
end)

test("goal: offline, the victory isn't announced as sent", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 1 } })
    apVictoriesResetForTesting()
    local restore = stub("apNetSendGoal", function() return false end)

    apVictoryWith("PLAYER_SHIP_HARD")
    check(shownKey("goal.not_sent"), "it says the multiworld doesn't know yet")
    check(not shownKey("goal.reached"), "and especially not the opposite")
    restore()
end)

test("goal: what didn't go out is retried, and only once", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 1 } })
    apVictoriesResetForTesting()

    local restore = stub("apNetSendGoal", function() return false end)
    apVictoryWith("PLAYER_SHIP_HARD")
    restore()

    local sent = 0
    restore = stub("apNetSendGoal", function() sent = sent + 1 return true end)
    check(apDeclareGoal() == true, "the connection returns, the goal goes out")
    equals(sent, 1, "once")
    check(apDeclareGoal() == true, "and a new call resends nothing")
    equals(sent, 1, "still once")
    restore()
end)

test("goal: reconnecting catches up on a victory earned offline", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = {}, goal = { kind = "victories", count = 1 },
    } })
    sim.tick(1)

    local restore = stub("apNetSendGoal", function() return false end)
    apVictoryWith("PLAYER_SHIP_HARD")
    restore()

    local sent = 0
    restore = stub("apNetSendGoal", function() sent = sent + 1 return true end)
    sim.netEvent("connected", { name = "Navigator", extra = {
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {},
        items = {}, loc = {}, goal = { kind = "victories", count = 1 },
    } })
    sim.tick(1)
    equals(sent, 1, "reconnecting declares the goal that was left pending")
    restore()
end)

test("goal: the same victory twice counts only once", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 2 } })
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)
    apVictoryWith("PLAYER_SHIP_HARD")
    apVictoryWith("PLAYER_SHIP_HARD")
    equals(sent, 0, "winning twice with the same ship doesn't finish the seed")
    restore()
end)

test("goal: in selection mode, only the named layouts count", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 2,
                         layouts = { "PLAYER_SHIP_STEALTH_2", "PLAYER_SHIP_CIRCLE_2" } } })
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)

    apVictoryWith("PLAYER_SHIP_HARD")
    apVictoryWith("PLAYER_SHIP_ROCK")
    equals(sent, 0, "two victories off the list don't count")

    apVictoryWith("PLAYER_SHIP_STEALTH_2")
    equals(sent, 0, "only one of the two targeted layouts")
    apVictoryWith("PLAYER_SHIP_CIRCLE_2")
    equals(sent, 1, "both: goal reached")
    restore()
end)

test("goal: an in-game victory goes through detection", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 1 },
                loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship" } })
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)

    apOnRunEnd("victory", "test")
    equals(sent, 1, "the goal was declared")
    restore()
end)

test("goal: offline, nothing is declared and nothing crashes", function()
    sim.startRun(true)
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)
    apVictoryWith("PLAYER_SHIP_HARD")
    equals(sent, 0, "with no seed, no goal to reach")
    equals(sim.errors, 0, "and no error")
    restore()
end)

local function playBranch(name)
    sim.gameEvent(name)
end

local function twoGifts()
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Nina", item = "Progressive Shields",
          sphere = 1, kind = "progression", cost = 40 },
        { location = "shop:2", slot = "Axel", item = "20 Scrap",
          sphere = 2, kind = "filler", cost = 25 },
    })
end

test("event: the relay sends a package without making it payable in the shop", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()
    apEventsResetForTesting()

    local sent = {}
    local restore = stub("apSendCheck", function(id) sent[#sent + 1] = id; return true end)
    playBranch("AP_EVT_PACKAGE_A")
    restore()

    equals(#sent, 1, "a check went out")
    equals(sent[1], "shop:1", "the one for the first unsold slot")
    check(sim.shown("Nina"), "the player sees who it went to")
end)

test("event: a gift already sent isn't shipped twice", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()
    apEventsResetForTesting()

    local restore = stub("apSendCheck", function() return false end)
    playBranch("AP_EVT_PACKAGE_A")
    restore()

    local gift = apShopGiftPeekNext()
    check(gift ~= nil, "the gift is still there")
    equals(gift.location, "shop:1", "and it's indeed the same one")
end)

test("event: an empty shop says so, it doesn't fake it", function()
    sim.startRun(true)
    apShopGiftsConfigure({})
    apEventsResetForTesting()
    playBranch("AP_EVT_PACKAGE_A")
    check(shownKey("event.gift.nothing"), "the player is warned")
end)

test("event: the Zoltan tithe pays into the shared pool", function()
    sim.startRun(true)
    apEventsResetForTesting()
    local deposited = 0
    local restore = stub("apEnergyLinkDeposit", function(joules) deposited = deposited + joules end)
    playBranch("AP_EVT_ZOLTAN_TITHE_A")
    restore()
    check(deposited > 0, "energy went out to others (" .. deposited .. " J)")
end)

test("event: the toll draws from the shared pool", function()
    sim.startRun(true)
    apEventsResetForTesting()
    local asked = 0
    local restore = stub("apEnergyLinkRequestFuel", function(units) asked = units; return true end)
    playBranch("AP_EVT_ZOLTAN_TITHE_B")
    restore()
    check(asked > 0, "fuel was requested from the pool")
    check(not shownKey("event.link.empty"), "and the player is not told the pool is empty before it answers")
end)

test("event: an empty pool doesn't lie to the player", function()
    sim.startRun(true)
    apEventsResetForTesting()
    local restore = stub("apEnergyLinkRequestFuel", function() return false end)
    playBranch("AP_EVT_ZOLTAN_TITHE_B")
    restore()
    check(shownKey("event.link.empty"), "the player knows the pool was empty")
end)

test("event: jamming the signal sends a trap to others", function()
    sim.startRun(true)
    apEventsResetForTesting()
    local sent = 0
    local restore = stub("apNetSendTrap", function() sent = sent + 1 end)
    local seen = stub("apTrapLinkPartnerSeen", function() return true end)
    playBranch("AP_EVT_ANOTHER_WORLD_B")
    seen()
    restore()
    equals(sent, 1, "a trap went out to the multiworld")
end)

test("event: with no one seen on TrapLink, the surge hits our own ship", function()
    sim.startRun(true)
    apEventsResetForTesting()
    local sent, queued = 0, {}
    local restore = stub("apNetSendTrap", function() sent = sent + 1 end)
    local seen = stub("apTrapLinkPartnerSeen", function() return false end)
    local queue = stub("apQueueItem", function(item) queued[#queued + 1] = item end)
    playBranch("AP_EVT_ANOTHER_WORLD_B")
    queue()
    seen()
    restore()
    equals(sent, 0, "nothing goes out into the void")
    equals(#queued, 1, "the trap comes back")
    equals(queued[1] and queued[1].kind, "trap", "as a trap on us")
    check(shownKey("event.trap.nobody"), "and the player is told why")
end)

test("event: offline, the power surge doesn't pretend it hit someone", function()
    sim.startRun(true)
    apEventsResetForTesting()
    local restore = stub("apNetSendTrap", function() return false end)
    sim.clearLog()
    playBranch("AP_EVT_ANOTHER_WORLD_B")
    restore()
    check(shownKey("event.trap.nobody"), "it says the surge dies at the relay")
    check(not shownKey("event.trap.sent"), "and especially not that it hit someone")
end)

test("event: the Zoltan tithe is the ONLY event that touches the shared pool", function()
    sim.startRun(true)

    for branch in pairs(_G.apEventBranchEffects) do
        if branch ~= "AP_EVT_ZOLTAN_TITHE_A" and branch ~= "AP_EVT_ZOLTAN_TITHE_B" then
            apEventsResetForTesting()
            local paid, drawn = 0, 0
            local rd = stub("apEnergyLinkDeposit", function(j) paid = paid + j end)
            local rp = stub("apEnergyLinkRequestFuel", function() drawn = drawn + 1; return 0 end)
            playBranch(branch)
            rp()
            rd()
            equals(paid, 0, branch .. " doesn't pay anything into the shared pool")
            equals(drawn, 0, branch .. " doesn't draw from it either")
        end
    end

    apEventsResetForTesting()
    local zoltan = 0
    local restore = stub("apEnergyLinkDeposit", function(joules) zoltan = zoltan + joules end)
    playBranch("AP_EVT_ZOLTAN_TITHE_A")
    restore()
    check(zoltan > 0, "and the Zoltan tithe, though, does pay (" .. zoltan .. " J)")
end)

test("event: absorbing the power surge doesn't touch the multiworld at all", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()
    apEventsResetForTesting()

    local sent, deposited, traps = 0, 0, 0
    local restoreCheck = stub("apSendCheck", function() sent = sent + 1; return true end)
    local restoreLink = stub("apEnergyLinkDeposit", function(j) deposited = deposited + j end)
    local restoreTrap = stub("apNetSendTrap", function() traps = traps + 1; return true end)
    playBranch("AP_EVT_ANOTHER_WORLD_A")
    restoreTrap()
    restoreLink()
    restoreCheck()

    equals(sent, 0, "no check: that's no longer this event's job")
    equals(deposited, 0, "no energy either")
    equals(traps, 0, "and the trap is the OTHER branch's job")
    check(_G.apEventBranchEffects["AP_EVT_ANOTHER_WORLD_A"] == nil,
        "the branch has no Lua effect at all anymore: everything happens on the XML side")
end)

test("event: the pirates hold another player's package and say whose", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Tester", item = "Progressive Shields",
          sphere = 1, kind = "progression", cost = 40, mine = true },
        { location = "shop:2", slot = "Axel", item = "20 Scrap",
          sphere = 2, kind = "filler", cost = 25 },
    })
    local box = sim.openChoiceBox("AP_EVT_HIJACK", 3)
    check(box.text:find("Axel", 1, true) ~= nil, "a friend's package before the player's own: " .. box.text)
    check(box.text:find("20 Scrap", 1, true) == nil, "not what's inside, only a vague word on it")
    check(box.text:find(apT("event.hijack.hint.filler"), 1, true) ~= nil,
        "with a word on what it is worth: junk here")
end)

test("event checks: the events hand out their own checks before the shop's packages", function()
    sim.startRun(true)
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["event:1"] = "Archipelago Event 1", ["shop:1"] = "Archipelago Shop 1" } })
    _G.apShopSlotCount = 1
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Axel", item = "20 Scrap", sphere = 1, kind = "filler", cost = 25 },
    })
    local restore = stub("apNetScoutedItem", function(key)
        if key == "event:1" then return { item = "Burst Laser II", slot = "Nina", kind = "useful" } end
    end)
    local box = sim.openChoiceBox("AP_EVT_HIJACK", 3)
    check(box.text:find("Nina", 1, true) ~= nil, "the pirates hold the event's own package: " .. box.text)
    check(box.text:find(apT("event.hijack.hint.useful"), 1, true) ~= nil, "with its worth")
    sim.player.currentScrap = 100
    _G.apEventBranchEffects["AP_EVT_HIJACK_B"]("AP_EVT_HIJACK_B")
    restore()
    check(apCheckAlreadySent("event:1"), "paying frees the event check")
    check(not apCheckAlreadySent("shop:1"), "the shop keeps its package")
end)

test("event: the pirates' package hints at a trap, so the player can leave it", function()
    sim.startRun(true)
    _G.apShopSlotCount = 1
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Axel", item = "Ice Trap", sphere = 1, kind = "trap", cost = 25 },
    })
    local box = sim.openChoiceBox("AP_EVT_HIJACK", 3)
    check(box.text:find(apT("event.hijack.hint.trap"), 1, true) ~= nil, "something feels off: " .. box.text)
    check(box.text:find(apT("event.hijack.hint.filler"), 1, true) == nil, "and only that")
end)

local function hintSeed(shopHints)
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2" },
                options = { shop_hints = shopHints } })
    sim.startRun(true)
    _G.apShopSlotCount = 2
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Axel", item = "Ice Trap", sphere = 1, kind = "trap", cost = 25 },
        { location = "shop:2", slot = "Nina", item = "Hookshot", sphere = 1, kind = "progression", cost = 40 },
    })
end

test("shop hints: the packages seen at an Archipelago beacon become hints, once each", function()
    hintSeed(1)
    local hinted = {}
    local restore = stub("apNetHintLocation", function(name) hinted[#hinted + 1] = name; return true end)
    sim.jumpArrive()
    equals(#hinted, 0, "nothing before the player reaches an Archipelago beacon")
    sim.gameEvent("AP_STORE_EVENT_3")
    check(#hinted >= 1 and hinted[1] == "Archipelago Shop 1", "the package on display is hinted: " .. tostring(hinted[1]))
    local count = #hinted
    apApplyShopGifts()
    equals(#hinted, count, "a package already hinted is not hinted again")
    restore()
end)

test("shop hints: a bought package's replacement is hinted at the next shop, not at once", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2",
                        ["shop:3"] = "Archipelago Shop 3", ["shop:4"] = "Archipelago Shop 4" },
                options = { shop_hints = 1 } })
    sim.startRun(true)
    _G.apShopSlotCount = 4
    local hinted = {}
    local restore = stub("apNetHintLocation", function(name) hinted[#hinted + 1] = name; return true end)
    local restoreSend = stub("apSendCheck", function() return true end)
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Axel", item = "Ice Trap", sphere = 1, kind = "trap", cost = 25 },
        { location = "shop:2", slot = "Nina", item = "Hookshot", sphere = 1, kind = "progression", cost = 40 },
        { location = "shop:3", slot = "Nina", item = "Grapple", sphere = 1, kind = "useful", cost = 40 },
        { location = "shop:4", slot = "Axel", item = "Lantern", sphere = 1, kind = "progression", cost = 40 },
    })
    sim.jumpArrive()
    sim.gameEvent("AP_STORE_EVENT_3")
    equals(#hinted, 3, "the three packages on the shelf")
    sim.buy("AP_GIFT_1")
    sim.tick(60)
    equals(#hinted, 3, "the bought box stays empty here: its replacement is not hinted yet")
    sim.jumpArrive()
    equals(#hinted, 3, "nor on a beacon with no shop")
    sim.gameEvent("AP_STORE_EVENT_3")
    restoreSend()
    restore()
    equals(hinted[4], "Archipelago Shop 4", "the next shop shows it, and hints it")
end)

test("shop hints: a scout that comes in after the arrival hints the shelf on display", function()
    hintSeed(1)
    local hinted = 0
    local restore = stub("apNetHintLocation", function() hinted = hinted + 1; return true end)
    apShopGiftsConfigure({})
    sim.jumpArrive()
    sim.gameEvent("AP_STORE_EVENT_3")
    equals(hinted, 0, "nothing on the shelf yet")
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Axel", item = "Ice Trap", sphere = 1, kind = "trap", cost = 25 },
    })
    restore()
    equals(hinted, 1, "the package that appears on the shelf is hinted")
end)

test("shop hints: off keeps the shop a secret", function()
    hintSeed(0)
    local hinted = 0
    local restore = stub("apNetHintLocation", function() hinted = hinted + 1; return true end)
    sim.gameEvent("AP_STORE_EVENT_3")
    restore()
    equals(hinted, 0, "no hint")
end)

test("event: winning the fight frees the pirates' package for free", function()
    for _, ending in ipairs({ "AP_HIJACK_WON", "AP_HIJACK_DEADCREW", "AP_HIJACK_YIELD" }) do
        sim.startRun(true)
        _G.apShopSlotCount = 2
        twoGifts()
        sim.openChoiceBox("AP_EVT_HIJACK", 3)
        apEventsResetForTesting()
        local scrapBefore = sim.player.currentScrap
        local sent = {}
        local restore = stub("apSendCheck", function(key) sent[#sent + 1] = key; return true end)
        playBranch(ending)
        restore()
        equals(#sent, 1, ending .. ": the package goes out")
        equals(sent[1], "shop:1", ending .. ": the one the pirates held")
        equals(sim.player.currentScrap, scrapBefore, ending .. ": nothing to pay")
        check(sim.shown("Nina"), ending .. ": the player sees who got it")
    end
end)

test("event: paying the pirates sends their package, an empty shop refunds", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()
    sim.openChoiceBox("AP_EVT_HIJACK", 3)
    local sent = {}
    local restore = stub("apSendCheck", function(key) sent[#sent + 1] = key; return true end)
    playBranch("AP_EVT_HIJACK_B")
    restore()
    equals(sent[1], "shop:1", "paid: the package goes out")

    sim.startRun(true)
    apShopGiftsConfigure({})
    sim.player.currentScrap = 50
    sim.openChoiceBox("AP_EVT_HIJACK", 3)
    sim.player.currentScrap = 30
    playBranch("AP_EVT_HIJACK_B")
    equals(sim.player.currentScrap, 50, "nothing to free: the 20 scrap come back")
end)

test("event: a fight won with no package left gives only the usual reward", function()
    sim.startRun(true)
    apShopGiftsConfigure({})
    local box = sim.openChoiceBox("AP_EVT_HIJACK", 3)
    equals(box.text, "AP_EVT_HIJACK", "no package: the XML text stays")
    apEventsResetForTesting()
    playBranch("AP_HIJACK_WON")
    equals(sim.errors, 0, "and no error")
    check(not shownKey("event.gift.nothing"), "no refund message: nothing was paid")
end)

test("event: the relay names both packages in its two responses", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()

    local box = sim.openChoiceBox("AP_EVT_PACKAGE")

    check(box.choices[1].text:find("Nina", 1, true) ~= nil,
        "the first response names the recipient: " .. box.choices[1].text)
    check(box.choices[1].text:find("Progressive Shields", 1, true) ~= nil,
        "and what's inside")
    check(box.choices[2].text:find("Axel", 1, true) ~= nil,
        "the second names the other one: " .. box.choices[2].text)
end)

test("event: each relay response ships THE package it announces", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()
    sim.openChoiceBox("AP_EVT_PACKAGE")
    apEventsResetForTesting()

    local sent = {}
    local restore = stub("apSendCheck", function(key) sent[#sent + 1] = key; return true end)
    playBranch("AP_EVT_PACKAGE_B")
    restore()

    equals(#sent, 1, "a single check went out")
    equals(sent[1], "shop:2", "and it's the one for the SECOND response, not the first in queue")

    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()
    sim.openChoiceBox("AP_EVT_PACKAGE")
    apEventsResetForTesting()

    sent = {}
    restore = stub("apSendCheck", function(key) sent[#sent + 1] = key; return true end)
    playBranch("AP_EVT_PACKAGE_A")
    restore()

    equals(sent[1], "shop:1", "the first response ships the first package")
end)

test("event: with no package to name, the relay still ships what it can", function()
    sim.startRun(true)
    _G.apShopSlotCount = 1
    apShopGiftsConfigure({
        { location = "shop:1", slot = "Nina", item = "Progressive Shields",
          sphere = 1, kind = "progression", cost = 40 },
    })
    local box = sim.openChoiceBox("AP_EVT_PACKAGE")
    check(box.choices[2].text:find("Nina", 1, true) ~= nil,
        "the second answer names the package it really ships: " .. box.choices[2].text)
    apEventsResetForTesting()

    local sent = {}
    local restore = stub("apSendCheck", function(key) sent[#sent + 1] = key; return true end)
    playBranch("AP_EVT_PACKAGE_B")
    restore()

    equals(#sent, 1, "the only available package still goes out")
    equals(sent[1], "shop:1", "and that's the one")
end)

test("event: offline, nothing crashes and everything gets logged", function()
    sim.startRun(true)
    apShopGiftsConfigure({})
    apEventsResetForTesting()

    local restoreTrap = stub("apNetSendTrap", nil)
    local restoreFuel = stub("apEnergyLinkRequestFuel", nil)
    local restoreDeposit = stub("apEnergyLinkDeposit", nil)
    for branch in pairs(_G.apEventBranchEffects) do
        playBranch(branch)
    end
    restoreDeposit()
    restoreFuel()
    restoreTrap()

    equals(sim.errors, 0, "no error reported to the engine")
    check(#_G.apEventLog > 0, "and every branch left a trace in the log")
end)

test("event: every wired branch carries a branch name from the XML", function()
    local count = 0
    for branch, effect in pairs(_G.apEventBranchEffects) do
        check(type(effect) == "function", branch .. " has an effect")
        check(branch:match("^AP_EVT_[A-Z_]+_[AB]$") ~= nil or branch:match("^AP_HIJACK_[A-Z]+$") ~= nil
              or branch:match("^AP_RUNNER_[A-Z]+$") ~= nil,
              branch .. " follows the form AP_EVT_<name>_<A|B>, or ends the pirates' or the runner's fight")
        count = count + 1
    end
    check(count >= 6, "at least six branches have an Archipelago effect (" .. count .. ")")
end)

test("TrapLink off broadcasts nothing", function()
    _G.apTrapLink.enabled = false
    sim.startRun(true)
    local sent = 0
    _G.apNetSendTrap = function() sent = sent + 1 end
    apQueueItem({ kind = "trap", eff = "fire" })
    drain()
    equals(sent, 0, "no broadcast")
    _G.apNetSendTrap = nil
end)

test("a trap received from our seed is broadcast to others", function()
    _G.apTrapLink.enabled = true
    sim.startRun(true)
    local sent = {}
    _G.apNetSendTrap = function(name) sent[#sent + 1] = name end
    apQueueItem({ kind = "trap", eff = "fire", display = "Fire Trap" })
    drain()
    equals(#sent, 1, "the trap goes out to the multiworld")
    equals(sent[1], "Fire Trap", "under its Archipelago name")
    _G.apNetSendTrap = nil
end)

test("a fire trap names the room by its system, never by a number", function()
    sim.startRun(true)
    local restore = stub("apRandomRoomId", function() return 4 end)
    apQueueItem({ kind = "trap", eff = "fire", display = "Fire Trap" })
    drain()
    restore()
    for _, line in ipairs(sim.screen) do
        check(not line:find(apT("trap.sprung", { what = "" }) .. apT("trap.title.fire"), 1, true),
            "the trap's name is not preceded by the word trap again: " .. line)
    end
    check(shownKey("trap.fire.system", { system = apSystemLabel("oxygen") }), "room 4 holds the oxygen system")
    check(not sim.shown("room 4"), "no bare number")
end)

test("a trap coming from the link is NOT rebroadcast", function()
    _G.apTrapLink.enabled = true
    sim.startRun(true)
    local sent = 0
    _G.apNetSendTrap = function() sent = sent + 1 end
    apTrapLinkReceive("Berserker", "Fire Trap")
    drain()
    equals(sent, 0, "nothing goes back out")
    check(#sim.player._fires > 0, "but the trap was indeed applied")
    _G.apNetSendTrap = nil
end)

test("a foreign trap's name is translated by keywords", function()
    equals(apTrapLinkTranslate("Ice Trap"), "system_damage", "'Ice', the project's classic")
    equals(apTrapLinkTranslate("Fire Trap"), "fire", "'Fire' starts a fire")
    equals(apTrapLinkTranslate("Hull Breach Trap"), "breach", "'Breach' wins over 'Hull'")
    equals(apTrapLinkTranslate("Damage Trap"), "hull_damage", "'Damage' damages the hull")
    equals(apTrapLinkTranslate("Gas Trap"), "fuel_leak", "'Gas' leaks fuel")
    equals(apTrapLinkTranslate("Explosion Trap"), "hull_damage", "'Explosion' is not 'ion'")
    equals(apTrapLinkTranslate("Confusion Trap"), "system_damage", "neither is 'Confusion'")
end)

test("a trap whose name says nothing still produces an effect", function()
    local effect = apTrapLinkTranslate("Banana Peel Of Doom")
    local known = false
    for _, name in ipairs({ "fire", "breach", "fuel_leak", "system_damage", "fleet_advance", "hull_damage" }) do
        if effect == name then known = true end
    end
    check(known, "the fallback picks one of our traps (got: " .. tostring(effect) .. ")")
end)

test("TrapLink does apply others' traps", function()
    _G.apTrapLink.enabled = true
    sim.startRun(true)
    apTrapLinkReceive("Berserker", "Hull Breach Trap")
    drain()
    check(sim.player._breaches > 0, "the requested breach opened")
end)

local function slotData(overrides)
    local base = {
        contract = 1,
        kinds = { "ship", "cap", "start", "filler" },
        kinds_required = { "ship", "cap" },
        items = {
            ["Rock Cruiser Key"] = { k = "ship", bp = "PLAYER_SHIP_ROCK" },
            ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 },
            ["Halberd Beam"] = { k = "shop", bp = "BEAM_2" },
        },
        shop = { mode = "rarity_boost", deliver = false, baseline = {} },
        links = {
            death = { enabled = false, trigger = "run_lost", effect = "crew_member" },
            energy = { enabled = false },
            trap = { enabled = false },
        },
    }
    for key, value in pairs(overrides or {}) do
        base[key] = value
    end
    return base
end

test("a compliant seed is accepted", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    check(apApplySlotData(slotData()), "the seed is playable")
    equals(_G.apContractState.refusal, nil, "no refusal")
end)

test("a check absent from the seed is neither announced nor sent", function()
    sim.startRun(true)
    connectNow()
    apApplySlotData(slotData({ loc = { ["sector:2"] = "Sector 2" } }))
    sim.clearLog()

    check(not apSendCheck("sector:7"), "the mod refuses a check the seed doesn't contain")
    check(not sim.shown("sector:7"), "and announces nothing to the player")

    check(apSendCheck("sector:2"), "the one in the seed goes out normally")
    apNotifyFlushForTesting()
    check(sim.shown("Sector 2"), "and is announced under its Archipelago name")
end)

local function connectOnSeed(fingerprint)
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({
        seed_hash = fingerprint,
        items = {
            ["20 Scrap"] = { k = "filler", res = "scrap", n = 20 },
            ["Progressive Shields"] = { k = "cap", sys = "shields", n = 1 },
        },
    }) })
    sim.tick(1)
end

test("an item replayed on launch is applied without announcing anything", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    connectOnSeed("CCC")
    sim.netEvent("item", { name = "Progressive Shields", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    apNetResetForTesting()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    connectOnSeed("CCC")
    sim.clearLog()
    sim.netEvent("item", { name = "Progressive Shields", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    equals((_G.apInventory.systemCaps or {}).shields, 2, "the cap is indeed rebuilt")
    check(not sim.shown("Progressive Shields"),
        "but the player doesn't see the announcement again on every launch")

    sim.netEvent("item", { name = "Progressive Shields", sender = "Nina", index = 1 })
    sim.tick(1)
    drain()
    check(sim.shown("Progressive Shields"), "a genuinely new item, though, is announced")
end)

test("a resource received at the menu isn't lost if the game closes before delivery", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.started = false
    connectOnSeed("DDD")
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    apNetResetForTesting()
    apFillerResetForTesting()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    connectOnSeed("DDD")
    local before = sim.player.currentScrap
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    equals(sim.player.currentScrap, before + 20,
        "never delivered, so never consumed: it comes back in the next session")
end)

test("resources already received don't come back on the next launch", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    connectOnSeed("AAA")
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
    local scrap = sim.player.currentScrap

    apNetResetForTesting()
    connectOnSeed("AAA")
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    equals(sim.player.currentScrap, scrap,
        "the server replays everything, but the scrap is only given once")
end)

test("coming back to a seed played before does not hand out its resources again", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    connectOnSeed("SEED-A")
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    apNetResetForTesting()
    connectOnSeed("SEED-B")
    sim.tick(1)
    drain()

    apNetResetForTesting()
    connectOnSeed("SEED-A")
    local scrap = sim.player.currentScrap
    sim.netEvent("item", { name = "20 Scrap", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()
    equals(sim.player.currentScrap, scrap, "seed A remembers its scrap was already given, even after seed B")
end)

test("a cap, though, reapplies on every launch", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.startRun(true)
    connectOnSeed("BBB")
    sim.netEvent("item", { name = "Progressive Shields", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    apNetResetForTesting()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    connectOnSeed("BBB")
    sim.netEvent("item", { name = "Progressive Shields", sender = "Nina", index = 0 })
    sim.tick(1)
    drain()

    equals((_G.apInventory.systemCaps or {}).shields, 2,
        "the cap is rebuilt from history, otherwise it would be lost")
end)

test("changing seed with unlocked ships on the profile cuts the connection and asks the question", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.unlocked = { PLAYER_SHIP_MANTIS = true }
    sim.durable["ap_seed_tag"] = "4242"
    _G.apNetState.connected = true
    sim.clearLog()

    local accepted = apApplySlotData(slotData({ seed_hash = "UNE_AUTRE" }))

    equals(accepted, false, "the seed isn't applied")
    check(apSeedChangeLeftovers(), "the question is asked to the player")
    check(sim.netCalls("Disconnect") > 0, "and the mod disconnects instead of playing the seed")
    sim.durable["ap_seed_tag"] = nil
    sim.unlocked = {}
    apSeedChangeAcknowledged()
end)

test("a non-empty profile with no known seed also asks the question", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.durable = {}
    sim.unlocked = { PLAYER_SHIP_MANTIS = true }
    _G.apNetState.connected = true
    sim.clearLog()

    equals(apApplySlotData(slotData({ seed_hash = "FIRST" })), false,
        "first seed on an already-played profile: refused")
    check(apSeedChangeLeftovers(), "the question is asked")
    equals(apSeedChangeReason(), "foreign",
        "and it states the real reason: these ships didn't come from Archipelago")

    sim.unlocked = {}
    apSeedChangeAcknowledged()
end)

test("answering no records the seed: the question doesn't come back", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.durable = {}
    sim.unlocked = { PLAYER_SHIP_MANTIS = true }
    _G.apNetState.connected = true

    equals(apApplySlotData(slotData({ seed_hash = "FIRST" })), false, "refused once")
    local fingerprint = apSeedChangeFingerprint()
    check(fingerprint ~= nil and fingerprint ~= 0, "the mod remembers the refused fingerprint")

    apNetRememberSeed(fingerprint)
    apSeedChangeAcknowledged()

    _G.apNetState.connected = true
    check(apApplySlotData(slotData({ seed_hash = "FIRST" })) ~= false,
        "on the next launch the same seed goes through, the player has decided")
    check(not apSeedChangeLeftovers(), "and no more question")

    sim.unlocked = {}
    sim.durable = {}
end)

test("answering no after playing another seed in the same session asks only once", function()
    sim.durable = {}
    sim.unlocked = {}
    apContractResetForTesting()
    _G.apNetState.connected = true
    check(apApplySlotData(slotData({ seed_hash = "OLD" })) ~= false, "a first seed is played")
    apNetRememberSeed(apSeedFingerprint())
    _G.apInventory = { ships = { "PLAYER_SHIP_MANTIS" }, shopAvailability = {} }
    sim.unlocked = { PLAYER_SHIP_MANTIS = true }

    _G.apNetState.connected = true
    equals(apApplySlotData(slotData({ seed_hash = "NEW" })), false, "the new seed is refused once")
    apNetRememberSeed(apSeedChangeFingerprint())
    apSeedChangeAcknowledged()

    _G.apNetState.connected = true
    check(apApplySlotData(slotData({ seed_hash = "NEW" })) ~= false, "after 'no', the new seed goes through")
    check(not apSeedChangeLeftovers(), "and the question does not come straight back")
    sim.unlocked = {}
    sim.durable = {}
end)

test("a new seed chosen with 'no' starts its consumed items from zero", function()
    sim.durable = { ap_seed_tag = "111", ap_items_done = "206" }
    apNetResetForTesting()
    apNetRememberSeed(222)
    equals(_G.apNetState.consumedUntil, -1, "nothing of the new seed counts as consumed")
    equals(sim.durable["ap_items_done_111"], "206", "the old seed keeps its own count")
    sim.durable = {}
end)

test("a refused seed doesn't record its fingerprint", function()
    apNetResetForTesting()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.durable = {}
    sim.unlocked = { PLAYER_SHIP_MANTIS = true }

    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ seed_hash = "AAA" }) })
    sim.tick(1)

    equals(sim.durable["ap_seed_tag"], nil,
        "otherwise the next launch would think the seed is settled and would ask nothing")

    sim.unlocked = {}
    sim.durable = {}
    apNetResetForTesting()
    apSeedChangeAcknowledged()
end)

test("changing seed with a blank profile bothers no one", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.unlocked = { PLAYER_SHIP_HARD = true }
    sim.durable["ap_seed_tag"] = "4242"
    _G.apNetState.connected = true

    check(apApplySlotData(slotData({ seed_hash = "ENCORE_UNE" })) ~= false,
        "the Kestrel is still there: it's not progress to lose")
    check(not apSeedChangeLeftovers(), "and no question")
    sim.durable["ap_seed_tag"] = nil
end)

test("the seed fingerprint survives an abrupt game close", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.durable = {}
    sim.meta = {}
    connectOnSeed("AAA")
    local written = sim.durable["ap_seed_tag"]
    check(written ~= nil and written ~= "0",
        "the fingerprint goes into the network module's memory, not just the FTL profile")

    sim.meta = {}
    apNetResetForTesting()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.unlocked = { PLAYER_SHIP_MANTIS = true }
    _G.apNetState.connected = true

    check(apApplySlotData(slotData({ seed_hash = "UNE_AUTRE" })) == false,
        "on the next launch the foreign seed is refused, whether the FTL profile is empty or not")
    check(apSeedChangeLeftovers(), "and the question is asked")
    sim.unlocked = {}
    sim.durable = {}
    apSeedChangeAcknowledged()
end)

test("with no durable memory the mod falls back to the FTL profile", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.durable = {}
    sim.net.durableMemory = false
    apNetResetForTesting()
    sim.unlocked = { PLAYER_SHIP_MANTIS = true }
    Hyperspace.metaVariables["ap_seed_tag"] = 4242
    _G.apNetState.connected = true

    check(apApplySlotData(slotData({ seed_hash = "UNE_AUTRE" })) == false,
        "an old Hyperspace still keeps the protection, less reliably")
    check(apSeedChangeLeftovers(), "and the question is asked anyway")
    Hyperspace.metaVariables["ap_seed_tag"] = 0
    sim.unlocked = {}
    sim.net.durableMemory = true
    apNetResetForTesting()
    apSeedChangeAcknowledged()
end)

test("a seed from a too-recent contract is REFUSED", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    check(not apApplySlotData(slotData({ contract = 99 })), "the seed is refused")
    check(sim.logged("SEED REFUSED"), "and the refusal is logged")
    check(shownKey("contract.refused"), "and shown to the player")
    check(sim.logged("update the mod"), "with what to do, in the player's language")
end)

test("a seed from a too-old contract is REFUSED", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    check(not apApplySlotData(slotData({ contract = 0 })), "the seed is refused")
    check(sim.logged("regenerate the seed"), "with what to do, in the player's language")
end)

test("a required kind that isn't implemented makes the seed REFUSED", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    check(not apApplySlotData(slotData({ kinds_required = { "ship", "telepathy" } })),
        "the seed is refused")
    check(sim.logged("telepathy"), "and the offending kind is named")
end)

test("a kind carried only by filler only warns", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    check(apApplySlotData(slotData({ kinds = { "ship", "confetti" } })), "the seed stays playable")
    check(sim.logged("WARNING"), "but the warning is there")
    check(shownKey("contract.partial"), "and the player is warned")
end)

test("unreadable slot_data is refused rather than half-applied", function()
    check(not apApplySlotData(nil), "nil is refused")
    check(not apApplySlotData({ kinds = {} }), "with no contract number, also refused")
end)

test("slot_data really configures all three links", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData(slotData({
        links = {
            death = { enabled = true, trigger = "any_crew_death", effect = "fire" },
            energy = { enabled = true },
            trap = { enabled = true },
        },
    }))
    equals(_G.apDeathLink.enabled, true, "DeathLink on")
    equals(_G.apDeathLink.trigger, "any_crew_death", "with its trigger")
    equals(_G.apDeathLink.effect, "fire", "and its effect")
    equals(_G.apEnergyLink.enabled, true, "EnergyLink on")
    equals(_G.apTrapLink.enabled, true, "TrapLink on")
end)

test("slot_data does lock shops before any item", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData(slotData({
        shop = { mode = "locked", deliver = false, baseline = { "BEAM_2" } },
    }))
    equals(sim.net.shopLocks.BEAM_2, true, "the object is removed from shops")
end)

test("a received item is translated into a game action", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData(slotData())
    sim.startRun(true)
    check(apReceiveItem("20 Scrap", "Berserker"), "the item is accepted")
    drain()
    equals(sim.player.currentScrap, 20, "and applied")
end)

test("an item without a descriptor is counted, not swallowed", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData(slotData())
    sim.startRun(true)
    check(not apReceiveItem("An Item That Does Not Exist", "Berserker"), "it is refused")
    equals(_G.apContractState.unknownItems, 1, "and counted")
    check(sim.logged("without descriptor"), "and logged")
end)

test("an item this mod doesn't know how to deliver says so, instead of counting it silently", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData({
        contract = CONTRACT, kinds = { "filler" }, kinds_required = {}, loc = {},
        items = { ["Future Thing"] = { k = "a_future_kind", n = 1 } },
    })
    sim.startRun(true)
    sim.clearLog()

    check(not apReceiveItem("Future Thing", "Berserker"), "the item is refused")
    equals(_G.apContractState.unknownKinds["a_future_kind"], 1, "and counted")
    check(shownKey("item.unknown", { name = "Future Thing" }),
        "the player reads the Archipelago name of what they just lost")
    check(not sim.shown("a_future_kind"), "and not the technical kind")

    sim.clearLog()
    check(not apReceiveItem("An Item That Does Not Exist", "Nina"), "same thing with no descriptor")
    check(shownKey("item.not_in_seed", { name = "An Item That Does Not Exist" }),
        "with no descriptor the seed does not hold it (given with !getitem): the player is told so")
end)

test("the anomaly counter is shown back at the menu", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData(slotData())
    apReceiveItem("Unknown", nil)
    sim.clearLog()
    sim.mainMenu()
    check(sim.logged("without descriptor"), "the player sees it at the menu, not never")
end)

test("the mod thinks in keys, the protocol in names", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData({
        contract = 1, kinds = {}, kinds_required = {}, items = {},
        loc = {
            ["shop:1"] = "Archipelago Shop 1",
            ["PLAYER_SHIP_HARD:sector:3"] = "Kestrel Cruiser A: Reach sector 3",
        },
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = 1 },
        links = {},
    })
    equals(apLocationNameFor("shop:1"), "Archipelago Shop 1", "key -> name")
    equals(apCheckKeyFor("Archipelago Shop 1"), "shop:1", "name -> key")
    equals(apLocationNameFor("shop:99"), nil,
        "a location absent from the seed has no name, and that's expected")
end)

test("a check goes out over the network under its Archipelago name", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplySlotData({
        contract = 1, kinds = {}, kinds_required = {}, items = {},
        loc = { ["shop:1"] = "Archipelago Shop 1" },
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = 1 },
        links = {},
    })
    local sent = {}
    local restore = stub("apNetSendCheck", function(name) sent[#sent + 1] = name end)

    apSendCheck("shop:1")
    equals(#sent, 1, "one send")
    equals(sent[1], "Archipelago Shop 1", "under the name the server knows")

    apSendCheck("shop:1")
    equals(#sent, 1, "and never twice")
    restore()
end)

test("the panel is closed by default", function()
    sim.startRun(true)
    sim.renderGui()
    equals(#sim.drawn, 0, "nothing is drawn until it's opened")
end)

test("TAB opens and closes the panel", function()
    sim.startRun(true)
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.renderGui()
    check(sim.drawnText("ARCHIPELAGO"), "open on the first press")

    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.renderGui()
    equals(#sim.drawn, 0, "closed on the second")
end)

local function systemNamed(name)
    for i = 0, sim.player.vSystemList:size() - 1 do
        if sim.player.vSystemList[i].name == name then
            return sim.player.vSystemList[i]
        end
    end
    return nil
end

test("cap: a system with no item stays stuck at level 1", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.shields = nil
    local shields = systemNamed("shields")
    shields.powerState.second = 1
    apSystemsForgetStartingPower()

    apApplySystemRules()
    equals(shields.maxLevel, 1, "shields are stuck at level 1")
end)

test("cap: each received item raises the cap by one notch", function()
    sim.startRun(true)
    local shields = systemNamed("shields")
    shields.powerState.second = 1
    apSystemsForgetStartingPower()

    for expected = 1, 4 do
        _G.apInventory.systemCaps.shields = expected
        apApplySystemRules()
        equals(shields.maxLevel, expected, "cap " .. expected)
    end
end)

test("cap: the FIRST item counts, even on a system that starts above 1", function()
    sim.startRun(true)
    apInventoryClear()
    local shields = systemNamed("shields")
    shields.powerState.second = 2
    apSystemsForgetStartingPower()
    apApplySystemRules()
    equals(shields.maxLevel, 2, "with no item, the ship keeps what it had")

    apInventoryAdd({ kind = "cap", sys = "shields", n = 1 })
    apApplySystemRules()
    equals(shields.maxLevel, 3, "the FIRST item gives one MORE notch, not the same one")

    apInventoryAdd({ kind = "cap", sys = "shields", n = 1 })
    apApplySystemRules()
    equals(shields.maxLevel, 4, "and the next one another")
end)

test("cap: a starting bonus opens its own notch, otherwise it's inert", function()
    sim.startRun(true)
    apInventoryClear()
    local engines = systemNamed("engines")
    engines.powerState.second = 2
    apSystemsForgetStartingPower()
    apApplySystemRules()
    equals(engines.maxLevel, 2, "with nothing, the cap equals what the ship had")

    apInventoryAdd({ kind = "start", sys = "engines", n = 1 })
    apApplySystemRules()
    equals(engines.maxLevel, 2, "received during the run, the bonus waits for the next one")
    engines.powerState.second = 2
    sim.startRun(true)
    engines = systemNamed("engines")
    equals(engines.powerState.second, 3, "the next run gets the level")
    equals(engines.maxLevel, 3, "the cap opens by one notch so the bonus fits")
end)

test("a head start received during a run waits for the next run, the cap with it", function()
    _G.apInventory = { ships = {}, systemCaps = { engines = 2 }, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    local engines = systemNamed("engines")
    local level = engines.powerState.second
    apApplySystemRules()
    local cap = engines.maxLevel
    apQueueItem({ kind = "start", sys = "engines", n = 1, display = "Engines Head Start" })
    drain()
    apApplySystemRules()
    equals(engines.maxLevel, cap, "no level an event or a store could sell before the run that gets it")
    sim.startRun(false)
    sim.tick(1)
    apApplySystemRules()
    equals(engines.maxLevel, cap, "nor after a Continue")
    sim.startRun(true)
    engines = systemNamed("engines")
    equals(engines.powerState.second, level + 1, "the next run starts with it")
    equals(engines.maxLevel, cap + 1, "and its cap counts it")
end)

test("cap: the game's maximum is never exceeded", function()
    sim.startRun(true)
    local shields = systemNamed("shields")
    shields.powerState.second = 1
    _G.apInventory.systemCaps.shields = 99

    apApplySystemRules()
    check(shields.maxLevel <= 8, "the game's maximum holds (" .. shields.maxLevel .. ")")
end)

test("cap: a starting bonus opens the notches it needs", function()
    sim.startRun(false)
    _G.apInventory.systemCaps.shields = 1
    _G.apInventory.startingUpgrades.shields = 3

    local shields
    for i = 0, sim.player.vSystemList:size() - 1 do
        if sim.player.vSystemList[i].name == "shields" then
            shields = sim.player.vSystemList[i]
        end
    end
    check(shields ~= nil, "the ship has shields")
    shields.powerState.second = 1

    apSystemsForgetStartingPower()
    sim.startRun(true)
    equals(shields.powerState.second, 4,
           "the three granted levels are applied: 1 starting + 3")
end)

test("cap: the same bonus applies as soon as the cap rises", function()
    sim.startRun(false)
    _G.apInventory.systemCaps.shields = 4
    _G.apInventory.startingUpgrades.shields = 2

    local shields
    for i = 0, sim.player.vSystemList:size() - 1 do
        if sim.player.vSystemList[i].name == "shields" then
            shields = sim.player.vSystemList[i]
        end
    end
    shields.powerState.second = 1

    sim.startRun(true)
    check(shields.powerState.second > 1,
          "the bonus is applied (" .. shields.powerState.second .. ")")
    check(shields.powerState.second <= 4, "without exceeding the cap")
end)

test("cap: a cap never drops below the level already reached", function()
    sim.startRun(true)
    local shields
    for i = 0, sim.player.vSystemList:size() - 1 do
        if sim.player.vSystemList[i].name == "shields" then
            shields = sim.player.vSystemList[i]
        end
    end
    shields.powerState.second = 4
    _G.apInventory.systemCaps.shields = 1

    apApplySystemRules()
    check(shields.maxLevel >= 4, "the cap stays at the level reached (" .. shields.maxLevel .. ")")
end)

test("cap: saving and continuing does not raise a system's cap", function()
    _G.apInventory.systemCaps.shields = 2
    _G.apInventory.startingUpgrades = {}
    sim.startRun(true)
    local shields
    for i = 0, sim.player.vSystemList:size() - 1 do
        if sim.player.vSystemList[i].name == "shields" then shields = sim.player.vSystemList[i] end
    end
    apApplySystemRules()
    local cap = shields.maxLevel
    check(cap < 8, "the cap is below the game's maximum, or the test proves nothing (" .. cap .. ")")
    shields.powerState.second = cap
    for _ = 1, 3 do
        sim.startRun(false)
        sim.tick(60)
        equals(shields.maxLevel, cap, "the cap has not moved after a reload")
        shields.powerState.second = shields.maxLevel
    end
end)

test("the overview tiles show their whole number, even a long one", function()
    local ships = {}
    for _, ship in ipairs(apGameData.ships) do
        ships[#ships + 1] = ship.name
    end
    _G.apInventory = { ships = ships, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    sim.keyDown(Defines.SDL.KEY_TAB)
    apDashboardPage("overview")
    -- Closer to FTL's big digits than the harness default.
    local measure = Graphics.freetype.easy_measureWidth
    Graphics.freetype.easy_measureWidth = function(size, text) return #tostring(text) * size * 0.8 end
    sim.renderGui()
    Graphics.freetype.easy_measureWidth = measure
    local fraction = apT("dash.fraction", { done = #ships, total = 28 })
    local whole = false
    for _, line in ipairs(sim.drawn) do
        if line == fraction then whole = true end
    end
    check(whole, "the layouts tile reads " .. fraction .. " in full, not cut with an ellipsis")
    sim.keyDown(Defines.SDL.KEY_TAB)
end)

test("the panel shows what the player has earned", function()
    _G.apInventory = {
        ships = { "PLAYER_SHIP_ROCK", "PLAYER_SHIP_MANTIS" },
        systemCaps = { shields = 3, cloaking = 1 },
        startingUpgrades = { shields = 2, reactor = 4 },
        shopAvailability = {},
    }
    sim.startRun(true)
    sim.keyDown(Defines.SDL.KEY_TAB)
    apDashboardPage("ships")
    sim.renderGui()
    check(sim.drawnText("Ship layouts unlocked: 2 of 28"), "the ships")

    apDashboardPage("systems")
    local cloaking = sim.systemStatus("cloaking")
    equals(cloaking, "0 upgrades received",
          "and never the ship's level, which is already visible on the ship screen")
    local shields, start = sim.systemStatus("shields")
    equals(shields, "2 upgrades received",
          "a cap of 3 means two upgrades received: level 1 is the game's own")
    check(not sim.drawnText("4/8") and not sim.drawnText("level 4"),
          "especially not the game's cap or the level, that's what used to read wrong")
    check(not sim.drawnText("shields") and not sim.drawnText("cloaking"),
          "and no blueprint id in the list")
    check(start ~= nil and sim.drawnText(apT("dash.system.start", { n = 2 })), "the starting bonus sits on its system")
    check(sim.drawnText("Reactor +4 at start"), "and the energy granted at the start")
    sim.keyDown(Defines.SDL.KEY_TAB)
end)

test("the energy granted at startup is really applied to the reactor", function()
    _G.apInventory = {
        ships = {}, systemCaps = { shields = 3 },
        startingUpgrades = { shields = 2, reactor = 4 }, shopAvailability = {},
    }
    sim.startRun(true)

    equals(sim.powerManager.currentPower.second, 8 + 4,
        "the four granted bars are added to the reactor's maximum")
    check(sim.logged("reactor: +4"), "and the log says so")
end)

test("loading a save doesn't regrant the starting energy", function()
    _G.apInventory = {
        ships = {}, systemCaps = {}, startingUpgrades = { reactor = 4 }, shopAvailability = {},
    }
    sim.startRun(false)

    equals(sim.powerManager.currentPower.second, 8, "the reactor hasn't moved")
end)

test("the panel also shows what stays LOCKED", function()
    _G.apInventory = {
        ships = {}, systemCaps = { shields = 1 }, startingUpgrades = {}, shopAvailability = {},
    }
    sim.startRun(true)
    sim.keyDown(Defines.SDL.KEY_TAB)
    apDashboardPage("systems")
    sim.renderGui()

    check(sim.drawnText("System blueprints: 1 of 16"), "the count is shown")
    equals(sim.systemStatus("cloaking"), "Locked", "a locked system is still listed, and marked locked")
    check(not sim.drawnText("Cloaking 1/3"), "but with no cap: there's nothing to say about it")
    sim.keyDown(Defines.SDL.KEY_TAB)
end)

test("the panel shows WHERE the goal stands, not just what it asks for", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    applySeed({ goal = { kind = "victories", count = 3 } })
    apToggleHud()
    sim.renderGui()
    check(sim.drawnText("Defeat the Flagship 3 times"), "with no victory yet, what to do")
    apToggleHud()

    local restore = stub("apNetSendGoal", function() return true end)
    apVictoryWith("PLAYER_SHIP_HARD")
    apVictoryWith("PLAYER_SHIP_ROCK")
    restore()
    apToggleHud()
    sim.renderGui()
    check(sim.drawnText("2 of 3"), "then two out of three")
    check(not sim.drawnText("Goal reached"), "and it's not reached yet")
    apToggleHud()
end)

test("the panel says when the goal is reached", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    applySeed({ goal = { kind = "victories", count = 1 } })
    local restore = stub("apNetSendGoal", function() return true end)
    apVictoryWith("PLAYER_SHIP_HARD")
    restore()

    apToggleHud()
    sim.renderGui()
    check(sim.drawnText("Goal reached"), "the panel announces the goal reached")
    check(sim.drawnText("Goal reached: Flagship defeated"), "in the singular, since only one was needed")
    apToggleHud()
end)

test("the panel says what it shows isn't a run, as long as there's no seed",
function()
    apContractResetForTesting()
    sim.startRun(true)
    apToggleHud()
    sim.renderGui()

    check(sim.drawnText("No seed loaded"), "the panel says no seed is loaded")
    check(sim.drawnText("local profile"), "and that what follows is the local profile")
    check(not sim.drawnText("0 / 0"), "no zero-over-zero ratio")
    apToggleHud()
end)

test("the panel says plainly there's nothing yet", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    sim.startRun(true)
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.renderGui()
    check(sim.drawnText(apT("dash.plus", { n = 0 })), "nothing is granted at the start, and it's stated")
    apDashboardPage("systems")
    sim.renderGui()
    check(sim.drawnText("System blueprints: 0 of 16"), "the count is zero, and it's stated")
    sim.keyDown(Defines.SDL.KEY_TAB)
end)

test("the check counter only counts THIS seed's locations", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    apApplySlotData({
        contract = 1, kinds = {}, kinds_required = {}, items = {},
        loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2" },
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = 2 },
        links = {},
    })
    local count = apCheckCount()
    equals(count.total, 2, "two locations in this seed")
    equals(count.sent, 0, "none sent")

    apSendCheck("shop:1")
    equals(apCheckCount().sent, 1, "one sent")
end)

test("the main menu says what to do as long as no run is loaded", function()
    apContractResetForTesting()
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("connect.title"))), "the connection form is there")
    check(sim.drawnText(apUi.upper(apT("connect.button"))), "with its button")
    check(sim.drawnText("Ctrl+V"), "and the paste key is named")
    check(sim.drawnText(apUi.upper(apT("connect.solo"))), "and the solo mode button, to play without a server")
end)

test("connection panel: no text can overflow, whatever the language", function()
    apContractResetForTesting()
    sim.renderMenu()
    local window = apConnectAreaForTesting("window")
    local right = window.x + window.w - 10
    local texts = { apUi.upper(apT("connect.title")), apUi.upper(apT("connect.button")),
                    apUi.upper(apT("connect.solo")) }
    for _, field in ipairs({ "connect.field.address", "connect.field.port",
                             "connect.field.slot", "connect.field.password" }) do
        texts[#texts + 1] = apT(field)
    end
    for _, line in ipairs(apUi.lines(9, apT("connect.keys"), apConnectAreaForTesting("message").w, 20)) do texts[#texts + 1] = line end
    for _, expected in ipairs(texts) do
        local found = nil
        for _, draw in ipairs(sim.draws) do
            if draw.text == expected then found = draw end
        end
        check(found ~= nil, expected .. " is drawn")
        if found then
            check(found.maxWidth ~= nil and found.maxWidth > 0,
                expected .. " has a maximum width, so it shrinks instead of overflowing")
            check(found.x + (found.maxWidth or 0) <= right, expected .. " stays inside the window")
            check(found.y >= window.y, expected .. " is not above it")
        end
    end
    check(sim.drawnParagraph(apT("connect.keys")), "the keys are written whole, line after line")
end)

test("a single item received reads as one upgrade, not two", function()
    _G.apInventory = { ships = {}, shopAvailability = {}, systemCaps = {}, startingUpgrades = {} }
    applySeed({ items = { ["Progressive Door System"] = { k = "cap", sys = "doors", n = 1 } } })
    sim.startRun(true)
    apQueueItem({ kind = "cap", sys = "doors", n = 1, display = "Progressive Door System" })
    drain()

    apToggleHud()
    apDashboardPage("systems")
    local detail = sim.systemStatus("doors")
    equals(detail, "1 upgrade received",
        "the internal cap is 2, but the player only received one item")
    apToggleHud()
end)

test("an incomplete system is never announced as finished", function()
    _G.apInventory = {
        ships = {}, systemCaps = { shields = 3 }, startingUpgrades = {}, shopAvailability = {},
    }
    applySeed({ caps = { shields = 6 } })
    sim.startRun(true)
    apToggleHud()
    apDashboardPage("systems")
    local detail = sim.systemStatus("shields")
    check(detail ~= nil and detail:find("2/6", 1, true),
        "two upgrades out of the seed's six, and it's stated")
    check(not (detail or ""):find("all upgrades", 1, true),
        "never 'all received' while some remain")
    apToggleHud()
end)

test("the panel says how many upgrades the seed still holds", function()
    _G.apInventory = {
        ships = {}, systemCaps = { doors = 3 }, startingUpgrades = {}, shopAvailability = {},
    }
    applySeed({ caps = { doors = 2 } })
    sim.startRun(true)
    apToggleHud()
    apDashboardPage("systems")
    local detail = sim.systemStatus("doors")
    check(detail ~= nil and (detail:find("all upgrades", 1, true)
            or detail:find("toutes les", 1, true)),
        "two upgrades received out of the two the seed holds: the system is finished")
    apToggleHud()
end)

test("the menu banner says whether the mod is connected", function()
    apNetDisconnect()
    sim.tick(1)
    check(apModBanner():find("ffline") or apModBanner():find("hors ligne"),
        "offline, it says so")

    connectNow()
    check(not (apModBanner():find("ffline") or apModBanner():find("hors ligne")),
        "connected, it no longer talks about an offline prototype")
end)

test("once the run has started, nothing from the menu stays on screen", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ goal = { kind = "victories", count = 5 } })
    sim.menuOpen = false
    sim.renderMenu()
    local drawn = #sim.drawn + #(sim.images or {})
    sim.menuOpen = true

    equals(drawn, 0, "no title, no logo, no goal, no connection panel")
end)

test("the hangar stays clean: nothing from the mod on top of the ship selection", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ goal = { kind = "victories", count = 5 } })
    sim.hangarOpen = true
    sim.renderMenu()
    local drawn = #sim.drawn + #(sim.images or {})
    sim.hangarOpen = false

    equals(drawn, 0, "the ship selection isn't covered by the title or the goal")
end)

test("a received archive counts, and the goal waits for it", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    apVictoriesResetForTesting()
    applySeed({ goal = { kind = "victories", count = 1, archives = 2 },
                kinds = { "archive" }, kinds_required = {} })
    sim.startRun(true)
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)

    apVictoryWith("PLAYER_SHIP_HARD")
    equals(sent, 0, "the victory isn't enough while archives are missing")

    apQueueItem({ kind = "archive", n = 1, display = "Archipelago Archive" })
    drain()
    equals(apReceivedArchives(), 1, "the first archive is counted")
    equals(sent, 0, "one out of two doesn't unlock anything")

    apQueueItem({ kind = "archive", n = 1, display = "Archipelago Archive" })
    drain()
    equals(apReceivedArchives(), 2, "the second one arrives")
    equals(sent, 1, "the last archive is enough: no need to win another run")
    apVictoryWith("PLAYER_SHIP_ROCK")
    equals(sent, 1, "and one more victory declares nothing again")
    restore()
end)

test("the requested difficulty is written under the goal, in small text", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ goal = { kind = "victories", count = 5, difficulty = "hard" } })
    sim.renderMenu()

    local big, small = nil, nil
    for _, draw in ipairs(sim.draws) do
        if draw.text:find("5", 1, true) and draw.size >= 12 then big = draw end
        if draw.text:find(apT("difficulty.hard"), 1, true) and draw.size < 12 then small = draw end
    end
    check(big ~= nil, "the goal stays big")
    check(small ~= nil, "and the difficulty is written small")
    check(small and big and small.y > big.y, "below, not beside")

    applySeed({ goal = { kind = "victories", count = 5 } })
    sim.renderMenu()
    local free = false
    for _, draw in ipairs(sim.draws) do
        if draw.text == apT("hud.goal.difficulty.any") then free = true end
    end
    check(free, "with no requirement, the line says so instead of disappearing")
end)

test("under Multiverse the goal's small print uses font 10, as Multiverse redraws font 9 much smaller", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    local game = _G.apGameName
    local function sizeOfDifficulty()
        applySeed({ goal = { kind = "victories", count = 5, difficulty = "hard" } })
        sim.renderMenu()
        for _, draw in ipairs(sim.draws) do
            if draw.text:find(apT("difficulty.hard"), 1, true) then return draw.size end
        end
    end
    _G.apGameName = "FTL: Faster Than Light"
    equals(sizeOfDifficulty(), 9, "the base game's font 9 reads well")
    _G.apGameName = "FTL Multiverse"
    equals(sizeOfDifficulty(), 10, "Multiverse's font 9 is tiny: font 10 instead")
    _G.apGameName = game
end)

test("the main menu shows the goal and progress at the top", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ goal = { kind = "victories", count = 5 } })
    sim.renderMenu()

    check(sim.drawnText("5") and (sim.drawnText("victor") or sim.drawnText("Victor")),
        "the goal can be read without opening the dashboard")

    local line = nil
    for _, draw in ipairs(sim.draws) do
        if draw.text:find("5", 1, true) and draw.size >= 12 then line = draw end
    end
    -- The left column: the connection panel's width, from 12 to 408, its middle at 210.
    check(line ~= nil and math.abs(line.x + (line.maxWidth or 0) / 2 - 210) <= 2, "it's centred in the left column")
    check(line and line.x < 640, "on the Archipelago side of the screen, under its logo")
    check(line and line.size == 12, "written as the window's heading, the game's heading size, not bigger")

    local frame = nil
    for _, image in ipairs(sim.images) do
        if image.texture and image.texture.name == "optionsUI_new.png" and image.y < 240 then frame = image end
    end
    check(frame ~= nil, "inside a window of the game, at the top of the screen")
    check(frame and frame.x >= 12 and frame.x + frame.w <= 408, "as wide as the connection panel, clear of FTL's logo")

    local title, image = false, false
    for _, draw in ipairs(sim.draws) do
        if draw.text == apT("hud.title") and draw.size >= 24 then title = true end
    end
    for _, draw in ipairs(sim.images or {}) do
        if draw.y < 80 and draw.w >= 40 then image = true end
    end
    check(title, "with the Archipelago name written large above")
    check(image, "and the logo beside it")
end)

test("the main menu shows a summary as soon as a run is loaded", function()
    _G.apInventory = {
        ships = { "PLAYER_SHIP_ROCK" }, systemCaps = { shields = 2 },
        startingUpgrades = { engines = 1 }, shopAvailability = {},
    }
    applySeed({})
    sim.renderMenu()
    check(sim.drawnText("Archipelago"), "the summary is there")
    check(sim.drawnText("1 ship"), "with the ships")
    check(sim.drawnText("/" .. #_G.apGameData.systems .. " systems"),
          "and the systems total comes from the same source as the panel")
    check(not sim.drawnText("1 ships"), "and in the singular, since there's only one")
    check(not sim.drawnText("multiworld"), "and the explanation is gone")
end)

local function soloSlotData(items)
    local descriptors = {}
    for _, name in ipairs(items) do
        descriptors[name] = { k = "filler", res = "scrap", n = 10 }
    end
    return {
        contract = 1,
        kinds = { "filler" },
        kinds_required = {},
        items = descriptors,
        loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2",
                ["shop:3"] = "Archipelago Shop 3" },
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = 3 },
        links = {},
    }
end

test("solo: starting solo mode is enough, no need to simulate a connection", function()
    sim.startRun(true)
    check(apSoloStart(), "solo mode starts")
    check(_G.apContractState.connected == true, "and it applied its seed's slot_data")

    local before = sim.player.currentScrap
    apSendCheck("PLAYER_SHIP_HARD:sector:2", "a sector")
    drain()
    check(sim.logged("item(s) delivered") or sim.player.currentScrap ~= before
          or #_G.apInventory.ships > 0,
          "and the first check did deliver something")
    check(not sim.logged("without descriptor"), "no item falls into the void")
    apSoloStop()
end)

test("solo: the status says how many items remain, and never drops below zero", function()
    sim.startRun(true)
    check(apSoloStart(), "solo mode starts")
    local total = #_G.apSoloOrder

    sim.clearLog()
    apSoloStatus()
    check(sim.logged("0/" .. total .. " items received, " .. total .. " remaining"),
        "before the first check, everything is still to be earned")

    local keys = {}
    for key in pairs(_G.apContractState.locNames) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        apSendCheck(key, "a check of the seed")
        drain()
    end

    sim.clearLog()
    apSoloStatus()
    check(sim.logged(total .. "/" .. total .. " items received, 0 remaining"),
        "at the end, the count is right and the remainder is zero")
    apSoloStop()
end)

test("solo: an ENTIRE run, from the first check to the last item", function()
    sim.startRun(true)
    check(apSoloStart(), "solo mode starts")

    local order = _G.apSoloOrder
    equals(#_G.apInventory.ships, 0, "we start with no ship unlocked")
    local shipsBefore = #_G.apInventory.ships
    local received = 0

    for index = 1, #order do
        if apSendCheck(apCheckKeyFor(order[index].location), "simulated run") then
            received = received + 1
        end
        drain(1)
    end
    drain(3)

    check(received > 0, "the checks went out")
    equals(_G.apSoloState.delivered, #order, "each location of the seed handed out its item")
    local waiting = 0
    for _, descriptor in ipairs(_G.apFillerPendingForTesting()) do
        if descriptor.kind == "filler" and descriptor.res == "crew" and sim.player:IsCrewFull() then
            waiting = waiting + 1
        end
    end
    equals(#_G.apFillerPendingForTesting(), waiting,
           "the queue only holds crew members waiting for a free seat")
    equals(sim.errors, 0, "no error reported to the engine throughout the whole run")

    check(#_G.apInventory.ships > shipsBefore,
          "ships were unlocked (" .. shipsBefore .. " -> "
          .. #_G.apInventory.ships .. ")")
    local caps = 0
    for _, value in pairs(_G.apInventory.systemCaps) do caps = caps + value end
    check(caps > 0, "system caps went up (" .. caps .. ")")
    check(not sim.logged("without descriptor"), "no item fell into the void")
    check(not sim.logged("kind not implemented"), "no unknown kind")

    local seen = 0
    for _, line in ipairs(sim.screen) do
        if line:find("Re") or line:find("Received") then seen = seen + 1 end
    end
    check(seen > 10, "the player saw their items arrive (" .. seen .. " messages)")

    apSoloStop()
end)

test("solo: the Archipelago shop is filled, not empty", function()
    sim.startRun(true)
    apShopGiftsResetForTesting()
    _G.apShopGifts = {}
    check(apSoloStart(), "solo mode starts")
    check(#(_G.apShopGifts or {}) > 0, "gifts are installed")
    local first = sim.rarityFor("AP_GIFT_1", 0)
    check(first.shortTitle.data ~= "Rien" and first.shortTitle.data ~= "Nothing",
          "and the first slot shows a recipient ('"
          .. tostring(first.shortTitle.data) .. "')")
    apSoloStop()
end)

test("solo: an already-applied seed takes priority over solo mode's own", function()
    sim.startRun(true)
    applySeed({ loc = { ["shop:1"] = "Archipelago Shop 1" } })
    local before = apLocationNameFor("shop:1")
    apSoloStart()
    equals(apLocationNameFor("shop:1"), before, "the seed already in place hasn't moved")
    apSoloStop()
end)

test("solo: with no data, solo mode tells the player instead of pretending", function()
    sim.startRun(true)
    local savedOrder = _G.apSoloOrder
    local savedData = _G.apSoloSlotData
    _G.apSoloSlotData = nil
    equals(apSoloStart(), false, "solo mode refuses to start")
    check(shownKey("solo.no_slot_data"), "and the player is warned on screen")

    _G.apSoloOrder = {}
    equals(apSoloStart(), false, "no order either")
    check(shownKey("solo.no_order"), "and they're warned there too")

    _G.apSoloOrder = savedOrder
    _G.apSoloSlotData = savedData
end)

test("solo mode is inactive until it's turned on", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    _G.apSoloOrder = { { item = "A", location = "x" } }
    apApplySlotData(soloSlotData({ "A" }))
    sim.startRun(true)

    apSendCheck("shop:1")
    equals(_G.apSoloState.delivered, 0, "no item delivered")
end)

test("each check delivers the next item", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    _G.apSoloOrder = {
        { item = "20 Scrap", location = "Archipelago Shop 1" },
        { item = "50 Scrap", location = "Archipelago Shop 2" },
    }
    apApplySlotData(soloSlotData({ "20 Scrap", "50 Scrap" }))
    sim.startRun(true)
    apSoloStart()

    apSendCheck("shop:1")
    equals(_G.apSoloState.delivered, 1, "the first check gives the first item")

    apSendCheck("shop:2")
    equals(_G.apSoloState.delivered, 2, "the second gives the next one")
    apSoloStop()
end)

test("a check already sent delivers nothing more", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    _G.apSoloOrder = {
        { item = "20 Scrap", location = "a" }, { item = "50 Scrap", location = "b" },
    }
    apApplySlotData(soloSlotData({ "20 Scrap", "50 Scrap" }))
    sim.startRun(true)
    apSoloStart()

    apSendCheck("shop:1")
    apSendCheck("shop:1")
    equals(_G.apSoloState.delivered, 1, "a single item for a single check")
    apSoloStop()
end)

test("the item takes the same path as a networked item", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    _G.apSoloOrder = { { item = "20 Scrap", location = "a" } }
    apApplySlotData(soloSlotData({ "20 Scrap" }))
    sim.startRun(true)
    apSoloStart()

    sim.player.currentScrap = 0
    apSendCheck("shop:1")
    drain()
    equals(sim.player.currentScrap, 10, "the item is really applied to the ship")
    apSoloStop()
end)

test("the end of the list is announced only once", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    _G.apSoloOrder = { { item = "20 Scrap", location = "a" } }
    apApplySlotData(soloSlotData({ "20 Scrap" }))
    sim.startRun(true)
    apSoloStart()

    sim.clearLog()
    apSendCheck("shop:1")
    apSendCheck("shop:2")
    apSendCheck("shop:3")
    local count = 0
    for _, line in ipairs(sim.log) do
        if line:find("all items", 1, true) then count = count + 1 end
    end
    equals(count, 1, "announced once, not on every check")
    apSoloStop()
end)

test("ship destruction is detected", function()
    sim.startRun(true)
    sim.clearLog()
    sim.player.bDestroyed = true
    sim.tick(30)
    check(sim.logged("RUN END: destroyed"), "destruction triggers the run end")
end)

test("losing the whole crew is detected, ship intact", function()
    sim.startRun(true)
    sim.tick(30)
    sim.clearLog()
    for i = 0, sim.player.vCrewList:size() - 1 do
        sim.player.vCrewList[i].bDead = true
    end
    sim.tick(30)
    check(not sim.logged("RUN END: crew"), "not at the first look: a crew teleporting is in neither ship for a moment")
    sim.tick(300)
    check(sim.logged("RUN END: crew"), "a run is also lost with no crew")
end)

test("a whole crew teleporting to the enemy is not a lost run, and the victory still counts", function()
    sim.startRun(true)
    sim.tick(30)
    sim.clearLog()
    local crew = sim.player.vCrewList
    sim.player.vCrewList = sim.vector({})
    sim.tick(120)
    sim.player.vCrewList = crew
    sim.tick(30)
    check(not sim.logged("RUN END"), "two seconds in transit: the run goes on")

    -- A crew loss declared all the same (an older version, or a longer transit) is taken back once they are aboard.
    sim.player.vCrewList = sim.vector({})
    sim.tick(600)
    check(sim.logged("RUN END: crew"), "ten seconds with nobody: lost")
    sim.player.vCrewList = crew
    sim.tick(30)
    check(sim.logged("crew aboard again"), "they came back: the run was not over")
    sim.clearLog()
    sim.gameEvent("BOSS_DESTROYED")
    check(sim.logged("RUN END: victory"), "and the flagship destroyed after that is a victory")
end)

test("a lost run on its end screen gets no item: it waits for the next run, and the run is not taken back", function()
    sim.startRun(true)
    sim.tick(30)
    for i = 0, sim.player.vCrewList:size() - 1 do
        sim.player.vCrewList[i].bDead = true
    end
    sim.tick(600)
    check(sim.logged("RUN END: crew"), "the whole crew died")
    sim.clearLog()
    local scrap = sim.player.currentScrap
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    apQueueItem({ kind = "filler", res = "crew", n = 1 })
    sim.tick(250)
    equals(sim.player.currentScrap, scrap, "no scrap thrown into the lost run")
    check(not sim.logged("crew aboard again"), "no crew member put aboard the dead ship to revive it")
    sim.startRun(true)
    scrap = sim.player.currentScrap
    sim.tick(250)
    equals(sim.player.currentScrap - scrap, 20, "the scrap goes into the next run")
end)

test("after a won run, a new run: the weapons still waiting all come aboard as room is made, once each", function()
    sim.startRun(true)
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    local marked = {}
    local restore = stub("apNetItemDelivered", function(index) marked[index] = (marked[index] or 0) + 1 return true end)
    sim.gameEvent("BOSS_DESTROYED")
    for i = 1, 10 do apQueueItem({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam", index = 100 + i }) end
    sim.tick(250)
    equals(#apFillerPendingForTesting(), 10, "held on the victory screen")
    sim.startRun(true)
    for _ = 1, 3 do
        sim.tick(250)
        sim.jumpArrive()
    end
    sim.tick(250)
    check(#apFillerPendingForTesting() > 0, "slots and cargo full: the rest waits for room, it is not thrown away")
    sim.cargo = {}
    sim.jumpArrive()
    sim.tick(250)
    restore()
    equals(#apFillerPendingForTesting(), 0, "nothing left waiting after a few jumps")
    for i = 1, 10 do
        equals(marked[100 + i], 1, "item " .. i .. " delivered once")
    end
end)

-- The same items, sent while there is no run to put them in: at the main menu before a new game, or on an end screen
-- before REJOUER. Both must end the same, nothing lost, nothing twice.
local function itemsBetweenRuns(endTheRun)
    apShopForgetSeed()
    apShopForgetOwed(_G.apSeedFingerprint and apSeedFingerprint() or 0)
    apFillerResetForTesting()
    _G.apShopConfig.deliver = true
    _G.apInventory.shopAvailability = {}
    local marked = {}
    local restore = stub("apNetItemDelivered", function(index) marked[index] = (marked[index] or 0) + 1 return true end)
    local items = { "BEAM_2", "LASER_BURST_3", "MISSILES_2", "DEFENSE_1", "COMBAT_1", "SCRAP_COLLECTOR" }
    endTheRun()
    for i, bp in ipairs(items) do
        apQueueItem({ kind = "shop", bp = bp, display = bp, index = 300 + i })
    end
    apQueueItem({ kind = "crew", race = "engi", display = "Engi", index = 400 })
    sim.tick(250)
    sim.player.bDestroyed = false
    sim.startRun(true)
    sim.tick(250)
    sim.jumpArrive()
    sim.tick(250)
    restore()
    local result = { pending = #apFillerPendingForTesting(), aboard = sim.delivered(), shop = {} }
    for i, bp in ipairs(items) do
        result.shop[bp] = (_G.apInventory.shopAvailability or {})[bp]
        result[bp] = marked[300 + i]
    end
    result.crew = marked[400]
    return result
end

test("items sent between runs: REJOUER after a game over or a victory ends like a new game from the menu", function()
    local fromMenu = itemsBetweenRuns(function()
        sim.startRun(true)
        sim.started = false
    end)
    local afterLoss = itemsBetweenRuns(function()
        sim.startRun(true)
        sim.tick(30)
        sim.player.bDestroyed = true
        sim.tick(30)
    end)
    local afterWin = itemsBetweenRuns(function()
        sim.startRun(true)
        sim.tick(30)
        sim.gameEvent("BOSS_DESTROYED")
    end)
    equals(fromMenu.pending, 0, "from the menu, nothing left waiting")
    for name, other in pairs({ ["game over"] = afterLoss, victory = afterWin }) do
        equals(other.pending, fromMenu.pending, name .. ": as many items waiting as from the menu")
        equals(other.aboard, fromMenu.aboard, name .. ": as much equipment aboard as from the menu")
        for bp, copies in pairs(fromMenu.shop) do
            equals(other.shop[bp], copies, name .. ": " .. bp .. " opened in the shop the same way")
            equals(other[bp], 1, name .. ": " .. bp .. " counted once")
        end
        equals(other.crew, 1, name .. ": the crew member counted once")
    end
end)

test("a crew just lost gets no item while the loss waits out a teleport: a recruit would bring the run back", function()
    sim.startRun(true)
    sim.tick(30)
    for i = 0, sim.player.vCrewList:size() - 1 do
        sim.player.vCrewList[i].bDead = true
    end
    sim.tick(20)
    check(not sim.logged("RUN END: crew"), "the loss is not called yet")
    local scrap = sim.player.currentScrap
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    apQueueItem({ kind = "filler", res = "crew", n = 1 })
    sim.tick(130)
    equals(sim.player.currentScrap, scrap, "nothing goes into a ship with nobody alive")
    sim.tick(400)
    check(sim.logged("RUN END: crew"), "the run is lost")
    check(not sim.logged("crew aboard again"), "no recruit brought the dead run back")
    sim.startRun(true)
    scrap = sim.player.currentScrap
    sim.tick(250)
    equals(sim.player.currentScrap - scrap, 20, "the scrap goes into the next run")
end)

test("a won run on its victory screen gets no item: it waits for the next run", function()
    sim.startRun(true)
    sim.tick(30)
    sim.gameEvent("BOSS_DESTROYED")
    check(sim.logged("RUN END: victory"), "the flagship is down")
    local scrap = sim.player.currentScrap
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    sim.tick(250)
    equals(sim.player.currentScrap, scrap, "no scrap thrown into the won run")
    sim.startRun(true)
    scrap = sim.player.currentScrap
    sim.tick(250)
    equals(sim.player.currentScrap - scrap, 20, "the scrap goes into the next run")

    -- A victory event with no end screen: the run goes on after a jump, and gets its items again.
    sim.gameEvent("BOSS_DESTROYED")
    scrap = sim.player.currentScrap
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    sim.tick(250)
    equals(sim.player.currentScrap, scrap, "held while the victory may be the end")
    sim.jumpArrive()
    sim.tick(250)
    equals(sim.player.currentScrap - scrap, 20, "the run went on: delivered")
end)

test("a ship lost while the flagship goes down still wins", function()
    sim.startRun(true)
    apVictoriesResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel A victory" } })
    sim.tick(30)
    sim.clearLog()

    -- Lost elsewhere first, the flagship's end arriving after all the same.
    sim.player.bDestroyed = true
    sim.tick(30)
    check(sim.logged("RUN END: destroyed"), "away from the flagship, a lost ship is a lost run at once")
    local before = apCheckCount().sent
    sim.gameEvent("BOSS_DESTROYED")
    check(sim.logged("RUN END: victory"), "the flagship destroyed after that is still a victory")
    check(apCheckCount().sent > before, "and its check is sent")

    -- At the flagship, with the flagship going down: no loss is called while its end may come.
    sim.startRun(true)
    sim.tick(30)
    sim.clearLog()
    sim.starMap.currentLoc.boss = true
    sim.enemy = sim.makeShip(1)
    sim.enemy.ship.hullIntegrity.first = 0
    sim.player.bDestroyed = true
    sim.tick(150)
    check(not sim.logged("RUN END: destroyed"), "no loss called while the flagship explodes")
    sim.gameEvent("BOSS_DESTROYED")
    check(sim.logged("RUN END: victory"), "the victory comes")
    sim.tick(900)
    check(not sim.logged("RUN END: destroyed"), "and no loss after it")

    -- A flagship that never goes down: the loss is only late.
    sim.startRun(true)
    sim.tick(30)
    sim.clearLog()
    sim.starMap.currentLoc.boss = true
    sim.enemy.ship.hullIntegrity.first = 0
    sim.player.bDestroyed = true
    sim.tick(900)
    check(sim.logged("RUN END: destroyed"), "ten seconds without the flagship's end: the run is lost")
    sim.enemy = nil
    sim.starMap.currentLoc.boss = false
end)

test("the run end is declared only once", function()
    sim.startRun(true)
    sim.player.bDestroyed = true
    sim.tick(30)
    sim.clearLog()
    sim.tick(300)
    check(not sim.logged("RUN END"), "no repeat after the first declaration")
end)

local SCREEN_W, SCREEN_H = 1280, 720

local function offScreen()
    for _, d in ipairs(sim.draws or {}) do
        local bottom = d.y + d.size + 5
        if d.x < 0 or d.y < 0 or d.x >= SCREEN_W or bottom > SCREEN_H then
            return string.format("size %d at (%d, %d), bottom at %d: '%s'",
                                 d.size, d.x, d.y, bottom, d.text)
        end
    end
    return nil
end

test("screen: the main menu's home view fits entirely on screen", function()
    apContractResetForTesting()
    sim.renderMenu()
    check(#sim.draws >= 3, "the three home lines are drawn (" .. #sim.draws .. ")")
    local issue = offScreen()
    check(issue == nil, "nothing off-screen at the main menu: " .. tostring(issue))
end)

local function overlap(draws)
    -- FTL's button fonts are ids, not sizes: 62 is about 18 pixels high, 63 about 24.
    local function box(d)
        local high = ({ [62] = 18, [63] = 24 })[tonumber(d.size)] or d.size
        return d.x, d.x + #d.text * 4, d.y, d.y + high + 3
    end
    for i = 1, #draws do
        for j = i + 1, #draws do
            local ax1, ax2, ay1, ay2 = box(draws[i])
            local bx1, bx2, by1, by2 = box(draws[j])
            -- The same word moved by up to three pixels is its own dark rim, not a collision.
            local rim = draws[i].text == draws[j].text and math.abs(draws[i].x - draws[j].x) <= 6
                and math.abs(draws[i].y - draws[j].y) <= 6
            if not rim and ax1 < bx2 and bx1 < ax2 and ay1 < by2 and by1 < ay2 then
                return string.format("'%s' (%d,%d) and '%s' (%d,%d)",
                    draws[i].text, draws[i].x, draws[i].y,
                    draws[j].text, draws[j].x, draws[j].y)
            end
        end
    end
    return nil
end

test("screen: nothing is drawn on top of anything else at the main menu", function()
    apContractResetForTesting()
    sim.renderMenu()
    check(#sim.draws >= 4, "the banner and the three home lines (" .. #sim.draws .. ")")
    local issue = overlap(sim.draws)
    check(issue == nil, "no overlap: " .. tostring(issue))
end)

test("screen: nothing overlaps either once the seed is applied", function()
    sim.startRun(true)
    applySeed({})
    sim.renderMenu()
    local issue = overlap(sim.draws)
    check(issue == nil, "no overlap: " .. tostring(issue))
end)

test("screen: the menu summary fits on screen once the seed is applied", function()
    sim.startRun(true)
    applySeed({})
    sim.renderMenu()
    check(#sim.draws >= 1, "the summary is drawn")
    local issue = offScreen()
    check(issue == nil, "nothing off-screen once connected: " .. tostring(issue))
end)

test("screen: system names are constrained to a column's width", function()
    _G.apInventory = {
        ships = {}, systemCaps = { weapons = 3, shields = 2 },
        startingUpgrades = {}, shopAvailability = {},
    }
    sim.startRun(true)
    applySeed({})
    apToggleHud()
    apDashboardPage("systems")
    local constrained, unconstrained = 0, {}
    local draws = {}
    for _, id in ipairs({ "weapons", "shields" }) do
        sim.systemStatus(id)
        for _, d in ipairs(sim.draws) do draws[#draws + 1] = d end
    end
    for _, d in ipairs(draws) do
        if d.text == "WEAPON CONTROL" or d.text == "SHIELDS" then
            if d.maxWidth ~= nil and d.maxWidth > 0 and d.maxWidth <= 220 then
                constrained = constrained + 1
            else
                unconstrained[#unconstrained + 1] = d.text
            end
        end
    end
    check(constrained >= 2, "system lines go through a constrained width")
    check(#unconstrained == 0, "none is written unconstrained: " .. (unconstrained[1] or ""))

    local noWidth = {}
    for _, d in ipairs(sim.draws) do
        if d.maxWidth == nil or d.maxWidth <= 0 then
            noWidth[#noWidth + 1] = d.text
        end
    end
    check(#noWidth == 0, #noWidth .. " panel line(s) with no width constraint: " .. (noWidth[1] or ""))
    apToggleHud()
end)

test("screen: the panel fits in its box, even packed full", function()
    local caps, starts = {}, {}
    for _, entry in ipairs(_G.apGameData.systems) do
        caps[entry.id] = entry.maxLevel
        starts[entry.id] = 1
    end
    starts.reactor = 8
    _G.apInventory = {
        ships = { "PLAYER_SHIP_ROCK", "PLAYER_SHIP_MANTIS", "PLAYER_SHIP_HARD" },
        systemCaps = caps, startingUpgrades = starts, shopAvailability = {},
    }
    sim.startRun(true)
    applySeed({})
    apToggleHud()
    for _, page in ipairs({ "overview", "ships", "systems" }) do
        apDashboardPage(page)
        sim.renderGui()
        -- The windows are cut from the game's Options window: their box is the area a click must hit to keep it open.
        local box
        for _, image in ipairs(sim.images) do
            if tostring(image.texture.name) == "optionsUI_new.png" then
                box = apDashboardAreaForTesting("window")
            end
        end
        check(box ~= nil, page .. ": the panel draws its box")
        local outside = {}
        for _, d in ipairs(sim.draws) do
            -- The outlined title fonts are numbered 61 to 63, not by their size.
            local tall = ({ [61] = 10, [62] = 18, [63] = 24 })[d.size] or d.size
            if box and (d.y < box.y or d.y + tall + 3 > box.y + box.h) then
                outside[#outside + 1] = string.format("y=%d '%s'", d.y, d.text)
            end
        end
        check(#outside == 0, page .. ": " .. #outside .. " line(s) outside the box: " .. (outside[1] or ""))
        check(box ~= nil and box.y + box.h <= 720, page .. ": and the box itself doesn't go off-screen")
    end
    apToggleHud()
end)

test("screen: the dashboard fits on screen", function()
    sim.startRun(true)
    applySeed({})
    apToggleHud()
    sim.renderGui()
    check(#sim.draws >= 5, "the panel draws its lines (" .. #sim.draws .. ")")
    local issue = offScreen()
    check(issue == nil, "nothing off-screen in the panel: " .. tostring(issue))
    apToggleHud()
end)

test("safety net: no resource ever drops below zero, in any test", function()
    local offenders = {}
    for where, count in pairs(sim.resourceNegativeIn or {}) do
        offenders[#offenders + 1] = where .. " (" .. count .. " times)"
    end
    table.sort(offenders)
    check(#offenders == 0, #offenders .. " drop(s) below zero: " .. (offenders[1] or ""))
end)

test("safety net: scrap never drops below zero, in any test", function()
    local offenders = {}
    for name, count in pairs(sim.scrapWentNegativeIn or {}) do
        offenders[#offenders + 1] = name .. " (" .. count .. " times)"
    end
    table.sort(offenders)
    check(#offenders == 0, #offenders .. " test(s) made scrap drop below zero: "
          .. (offenders[1] or ""))
end)

local SYSTEM_IDS = {
    "shields", "engines", "oxygen", "medbay", "clonebay", "weapons", "drones", "teleporter",
    "cloaking", "pilot", "sensors", "doors", "hacking", "mind", "battery", "artillery",
}

test("safety net: no system id ever reached the screen across the whole suite", function()
    local offenses = {}
    for _, line in ipairs(sim.everShown or {}) do
        for _, id in ipairs(SYSTEM_IDS) do
            if line:find("%f[%w]" .. id .. "%f[%W]") ~= nil then
                offenses[#offenses + 1] = id .. " in '" .. line .. "'"
            end
        end
    end
    check(#offenses == 0, "none: " .. (offenses[1] or "") ..
          (#offenses > 1 and (" (and " .. (#offenses - 1) .. " more)") or ""))
end)

test("safety net: no ship blueprint name ever reached the screen", function()
    local offenses = {}
    for _, line in ipairs(sim.everShown or {}) do
        if line:find("PLAYER_SHIP_", 1, true) ~= nil
            and line:find("PLAYER_SHIP_TESTE", 1, true) == nil then
            offenses[#offenses + 1] = line
        end
    end
    check(#offenses == 0, "none: " .. (offenses[1] or ""))
end)

local function onTheHomeScreen()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.renderMenu()
end

test("home screen: typing fills the focused field", function()
    onTheHomeScreen()
    sim.type("Navigator")
    equals(apConnectState().slot, "Navigator", "the slot name is typed, including the capital")
    equals(apConnectState().uri, "archipelago.gg", "and the default address hasn't moved")
end)

test("home screen: a slot name with a space can be typed", function()
    onTheHomeScreen()
    sim.type("Player 1 ")
    equals(apConnectState().slot, "Player 1 ", "the space goes in like any character")
    local sentSlot
    local restore = stub("apNetConnect", function(_, slot) sentSlot = slot return true end)
    apConnectNow()
    restore()
    equals(sentSlot, "Player 1", "and a stray space at the end is not sent to the server")
end)

test("home screen: Caps Lock types capitals, and Shift with it types lower case", function()
    onTheHomeScreen()
    sim.keyDown(Defines.SDL.KEY_CAPSLOCK)
    sim.keyUp(Defines.SDL.KEY_CAPSLOCK)
    sim.keyDown(Defines.SDL.KEY_b)
    sim.keyDown(Defines.SDL.KEY_LSHIFT)
    sim.keyDown(Defines.SDL.KEY_e)
    sim.keyUp(Defines.SDL.KEY_LSHIFT)
    sim.keyDown(Defines.SDL.KEY_n)
    sim.keyDown(Defines.SDL.KEY_CAPSLOCK)
    sim.keyUp(Defines.SDL.KEY_CAPSLOCK)
    sim.keyDown(Defines.SDL.KEY_x)
    equals(apConnectState().slot, "BeNx", "Caps Lock on, Shift flips one letter back, Caps Lock off again")
end)

local function typeKeys(keys)
    for _, key in ipairs(keys) do
        if type(key) == "table" then
            sim.keyDown(Defines.SDL.KEY_LSHIFT)
            sim.keyDown(key[1])
            sim.keyUp(Defines.SDL.KEY_LSHIFT)
        else
            sim.keyDown(key)
        end
    end
end

local function onTheAddressField()
    onTheHomeScreen()
    sim.keyDown(Defines.SDL.KEY_UP)
    sim.keyDown(Defines.SDL.KEY_UP)
    for _ = 1, 20 do sim.keyDown(Defines.SDL.KEY_BACKSPACE) end
end

test("home screen: with an older module, an address can be typed on a French keyboard", function()
    sim.net.client.CaptureText, sim.net.client.TakeText = nil, nil
    onTheAddressField()
    -- "a.b" then ":1" the French way: Shift + the ";" key for the dot, the ":" key of its own.
    typeKeys({ Defines.SDL.KEY_a, { Defines.SDL.KEY_SEMICOLON }, Defines.SDL.KEY_b,
               Defines.SDL.KEY_COLON, Defines.SDL.KEY_1 })
    equals(apConnectState().uri, "a.b:1", "the dot and the colon come out right")
end)

test("home screen: the panel takes the text typed with the player's keyboard layout (AZERTY)", function()
    onTheHomeScreen()
    equals(sim.net.capture, true, "the panel asks the module for the typed text")
    sim.layoutText = false
    -- AZERTY: Shift and the "&" key types "1". The key codes say "&", the text says "1".
    sim.keyDown(Defines.SDL.KEY_LSHIFT)
    sim.net.typed = "Zac 1\195\169"
    sim.keyDown(string.byte("&"))
    sim.keyUp(Defines.SDL.KEY_LSHIFT)
    sim.renderMenu()
    equals(apConnectState().slot, "Zac 1", "the text goes in, the accent the field cannot hold left out")
    sim.keyDown(Defines.SDL.KEY_UP)
    for _ = 1, 10 do sim.keyDown(Defines.SDL.KEY_BACKSPACE) end
    sim.net.typed = "38a281"
    sim.renderMenu()
    equals(apConnectState().port, "38281", "the port keeps only digits")
    sim.layoutText = nil
    sim.startRun(true)
    equals(sim.net.capture, false, "a run gives the game its text back")
end)

test("home screen: the numeric keypad types digits and dots", function()
    onTheAddressField()
    typeKeys({ Defines.SDL.KEY_KP0 + 1, Defines.SDL.KEY_KP9, Defines.SDL.KEY_KP_PERIOD, Defines.SDL.KEY_KP0 + 2 })
    equals(apConnectState().uri, "19.2", "an IP address can be typed on the keypad")
end)

test("home screen: an address typed with its port keeps that port", function()
    onTheAddressField()
    typeKeys({ Defines.SDL.KEY_h, Defines.SDL.KEY_o, Defines.SDL.KEY_s, Defines.SDL.KEY_t,
               Defines.SDL.KEY_COLON, Defines.SDL.KEY_5, Defines.SDL.KEY_4 })
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.type("Navigator")
    local sentAddress
    local restore = stub("apNetConnect", function(address) sentAddress = address return true end)
    apConnectNow()
    restore()
    equals(sentAddress, "host:54", "its port is used, not the default one glued after it")
end)

test("an address typed with a slash at the end still connects on the right port", function()
    onTheHomeScreen()
    local sentAddress
    local restore = stub("apNetConnect", function(address) sentAddress = address return true end)
    sim.type("Navigator")
    sim.keyDown(Defines.SDL.KEY_UP)
    sim.keyDown(Defines.SDL.KEY_UP)
    sim.type("/")
    apConnectNow()
    restore()
    equals(sentAddress, "archipelago.gg:38281", "the slash is dropped before the port is added")
end)

test("home screen: no default slot name, ever", function()
    onTheHomeScreen()
    local state = apConnectState()
    equals(state.slot, "", "the slot field is empty on startup")
    equals(state.password, "", "and so is the password")
    equals(state.uri, "archipelago.gg", "the address, though, has a value useful to everyone")
    equals(state.port, "38281", "and Archipelago's standard port")

    sim.renderMenu()
    check(not sim.drawnText("Navigator"),
        "and none of our test data names shows up in the form")
end)

test("home screen: a successful connection is offered again on the next launch", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.net.last = { uri = "archipelago.gg:60438", slot = "Navigator" }
    sim.renderMenu()

    local state = apConnectState()
    equals(state.uri, "archipelago.gg", "the address is picked up")
    equals(state.port, "60438", "so is the port, split off at the last colon")
    equals(state.slot, "Navigator", "and the slot name")
    equals(state.password, "", "the password, though, is never remembered")
    equals(state.focus, 4, "the cursor waits where there's still something to type")
end)

test("home screen: with no successful connection, nothing is offered again", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.net.last = { uri = "", slot = "" }
    sim.renderMenu()

    equals(apConnectState().slot, "", "the slot field stays empty")
    equals(apConnectState().uri, "archipelago.gg", "and the address keeps its value useful to everyone")
end)

test("network: an unresponsive server is reported, only once", function()
    sim.startRun(true)
    apNetResetForTesting()
    apNetConnect("archipelago.gg:60438", "Navigator", "")
    sim.clearLog()

    for _ = 1, 3 do
        sim.netEvent("error", { name = "unreachable", extra = "Timer Expired" })
    end
    sim.tick(400)

    check(shownKey("net.error.unreachable"), "the player learns the server isn't responding")
    local said = 0
    for _, line in ipairs(sim.screen) do
        if line:find(apT("net.error.unreachable"), 1, true) then said = said + 1 end
    end
    equals(said, 1, "and only once, not on every retry")
end)

test("home screen: Advanced Edition off is announced under the goal", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    applySeed({ goal = { kind = "victories", count = 3 } })

    sim.dlc = true
    sim.renderMenu()
    check(not sim.drawnText(apT("hud.advanced_off")),
        "nothing to say while advanced content is active")

    sim.dlc = false
    sim.renderMenu()
    check(sim.drawnText(apT("hud.advanced_off")),
        "off, the player is warned: the seed hands out systems that don't exist without it")
    sim.dlc = true
end)

test("hangar: Advanced Edition off is said over the game's toggle, where it is turned on", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    applySeed({ goal = { kind = "victories", count = 3 } })
    sim.hangarOpen = true

    sim.dlc = true
    sim.renderMenu()
    check(not sim.drawnText(apT("hangar.advanced_off")), "nothing while advanced content is on")

    sim.dlc = false
    sim.renderMenu()
    check(sim.drawnText(apT("hangar.advanced_off")), "off: the hangar says to turn it on")
    local area = apHangarAdvancedAreaForTesting()
    local placed = false
    for _, draw in ipairs(sim.draws) do
        if draw.text == apT("hangar.advanced_off") and draw.y >= area.y and draw.y < area.y + area.h then
            placed = true
        end
    end
    check(placed, "just above the game's Advanced Edition toggle")
    Hyperspace.Mouse = { position = { x = 580, y = 440 } }
    sim.renderMenu()
    check(not sim.drawnText(apT("hangar.advanced_off")), "not over the description FTL shows for a system pointed at")
    Hyperspace.Mouse = nil

    apContractResetForTesting()
    sim.renderMenu()
    check(not sim.drawnText(apT("hangar.advanced_off")), "a normal FTL game without a seed is left alone")
    sim.dlc = true
    sim.hangarOpen = false
end)

test("home screen: nothing is drawn on top of options, stats, credits or saves", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    applySeed({ goal = { kind = "victories", count = 3 } })

    sim.subScreen = nil
    sim.renderMenu()
    check(#sim.drawn > 0, "on the bare home screen, the mod is displayed")

    for _, screen in ipairs({ "options", "scores", "credits", "sauvegardes" }) do
        sim.subScreen = screen
        sim.renderMenu()
        equals(#sim.drawn, 0, "screen '" .. screen .. "' open: the mod stays silent")
    end
    sim.subScreen = nil
    -- FTL's welcome window of a new profile (or its new game question), which only the module sees.
    sim.menuWindowOpen = true
    sim.renderMenu()
    equals(#sim.drawn, 0, "the welcome window of a new profile open: the mod stays silent")
    sim.menuWindowOpen = nil
end)

test("home screen: CONTINUE refuses a run saved by the other build of the mod (Multiverse or not), saying why", function()
    apMenuGuessReset()
    Hyperspace.metaVariables.ap_profile_seen = 1
    sim.subScreen = nil
    local mine = _G.apGameName == "FTL Multiverse" and 2 or 1
    sim.startRun(true)
    equals(Hyperspace.metaVariables.ap_run_edition, mine, "a run marks the profile with its build")
    sim.menuOpen = true
    Hyperspace.App.menu.bOpen = true
    local said = {}
    local restore = stub("apNotifyUrgent", function(text) said[#said + 1] = text end)
    local mouse = Hyperspace.Mouse
    local function clickContinue()
        Hyperspace.Mouse = { position = { x = 1090, y = 305 } }
        local result = Defines.Chain.CONTINUE
        for _, fn in ipairs(sim.handlers.ON_MOUSE_L_BUTTON_DOWN) do
            local chain = fn(1090, 305)
            if chain == Defines.Chain.PREEMPT then result = chain break end
        end
        return result
    end
    equals(clickContinue(), Defines.Chain.CONTINUE, "its own build's run: CONTINUE goes through")
    equals(#said, 0, "and nothing is said")
    Hyperspace.metaVariables.ap_run_edition = 3 - mine
    equals(clickContinue(), Defines.Chain.PREEMPT, "the other build's run: CONTINUE is refused")
    equals(said[1], apT(mine == 2 and "menu.continue.other_vanilla" or "menu.continue.other_mv"), "and says why")
    -- Under the connection form (bottom at y 478) a long message has little room above the home's usual limit:
    -- the refusal shows all the same.
    restore()
    local stack = _G.apHomeStackBottom
    _G.apHomeStackBottom = 520
    apNotifyUrgent(apT("menu.continue.other_mv") .. " " .. apT("menu.continue.other_vanilla"))
    apNotifyPlaceMenu()
    apDrawToasts()
    local toasts = apToastsForTesting()
    check(toasts[#toasts].shown == true, "the refusal is drawn under the form, even below the usual limit")
    local count = #toasts
    apNotifyUrgent(apT("menu.continue.other_mv") .. " " .. apT("menu.continue.other_vanilla"))
    equals(#apToastsForTesting(), count, "clicking again doesn't stack the same message")
    apNotifyWithdraw(apT("menu.continue.other_mv") .. " " .. apT("menu.continue.other_vanilla"))
    _G.apHomeStackBottom = stack
    restore = stub("apNotifyUrgent", function(text) said[#said + 1] = text end)
    local before = #said
    Hyperspace.Mouse = { position = { x = 1090, y = 360 } }
    sim.click(1090, 360)
    equals(#said, before, "NEW GAME, just below, is left alone")
    sim.startRun(true)
    equals(Hyperspace.metaVariables.ap_run_edition, mine, "a new run of this build takes the profile back")
    Hyperspace.Mouse = mouse
    restore()
    Hyperspace.App.menu.bOpen = false
end)

test("home screen: without our library, clicks on FTL's buttons tell which window covers the panel", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apMenuGuessReset()
    sim.officialLibrary = true
    Hyperspace.metaVariables.ap_profile_seen = 1
    sim.subScreen = nil
    sim.renderMenu()
    check(#sim.drawn > 0, "on the bare home screen, the panel shows")
    sim.click(1100, 538)
    sim.renderMenu()
    equals(#sim.drawn, 0, "OPTIONS clicked: the panel steps aside")
    sim.click(200, 400)
    sim.renderMenu()
    equals(#sim.drawn, 0, "a click in the options (Language, where DEMO MODE was) changes nothing")
    -- FTL's list starts lower under Multiverse (ten languages, not eleven).
    local firstLanguage = _G.apGameName == "FTL Multiverse" and 205 or 187
    sim.click(330, 403)
    sim.click(900, 300)
    sim.click(640, firstLanguage + 18)
    sim.click(640, firstLanguage + 3 * 37 + 19)
    sim.click(960, 458)
    sim.renderMenu()
    equals(#sim.drawn, 0, "a click beside the list or between two languages leaves it open: DONE is under it")
    sim.click(640, firstLanguage + 3 * 37)
    sim.renderMenu()
    equals(#sim.drawn, 0, "a language picked: back to the options")
    sim.click(330, 403)
    sim.keyDown(27)
    sim.renderMenu()
    equals(#sim.drawn, 0, "Escape in the list of languages closes only that list: still in the options")
    sim.click(800, 369)
    sim.click(500, 300)
    sim.keyDown(27)
    sim.renderMenu()
    equals(#sim.drawn, 0, "same in the keys window, whatever is clicked in it")
    sim.click(800, 369)
    sim.click(1135, 635)
    sim.renderMenu()
    equals(#sim.drawn, 0, "its CLOSE leads back to the options too")
    sim.click(960, 458)
    sim.renderMenu()
    check(#sim.drawn > 0, "DONE closes the options: the panel is back")
    sim.click(1130, 480)
    sim.renderMenu()
    equals(#sim.drawn, 0, "STATS")
    sim.keyDown(27)
    sim.renderMenu()
    check(#sim.drawn > 0, "Escape closes it")
    sim.click(1100, 596)
    sim.click(640, 360)
    sim.renderMenu()
    check(#sim.drawn > 0, "the credits end at any click")
    sim.officialLibrary = nil
    apMenuGuessReset()
    sim.click(1100, 538)
    sim.renderMenu()
    check(#sim.drawn > 0, "with our library the window itself is read, no guess")
end)

test("home screen: without our library, a window of another size still tells OPTIONS from a click elsewhere", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apMenuGuessReset()
    sim.officialLibrary = true
    Hyperspace.metaVariables.ap_profile_seen = 1
    sim.subScreen = nil
    local mouse = Hyperspace.Mouse
    -- A 1920x1080 window: the event says 1650,807, the game's position is 1100,538 (OPTIONS).
    Hyperspace.Mouse = { position = { x = 1100, y = 538 } }
    sim.click(1650, 807)
    sim.renderMenu()
    equals(#sim.drawn, 0, "OPTIONS clicked in a bigger window: the panel steps aside")
    Hyperspace.Mouse = mouse
    sim.officialLibrary = nil
    apMenuGuessReset()
end)

test("home screen: without our library, OK of the missing module window does not count as a click on STATS", function()
    apContractResetForTesting()
    apMenuGuessReset()
    local present = sim.net.present
    sim.net.present = false
    sim.officialLibrary = true
    Hyperspace.metaVariables.ap_profile_seen = 1
    apConnectResetForTesting()
    sim.renderMenu()
    check(apConnectQuestionOpen(), "the window opens on its own")
    local ok = apConnectAreaForTesting("moduleOk")
    check(ok.y <= 480 and ok.y + ok.h >= 480 and ok.x + ok.w > 780, "its OK sits where FTL's STATS is")
    sim.click(ok.x + ok.w - 10, 480)
    check(not apConnectQuestionOpen(), "OK closes it")
    sim.renderMenu()
    check(#sim.drawn > 0, "and the panel stays")
    sim.officialLibrary = nil
    apMenuGuessReset()
    sim.net.present = present
    apConnectResetForTesting()
end)

test("home screen: without our library, a profile never seen keeps the panel off FTL's welcome window", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apMenuGuessReset()
    sim.officialLibrary = true
    Hyperspace.metaVariables.ap_profile_seen = 0
    local language = sim.gameLanguage
    sim.gameLanguage = "en"
    sim.renderMenu()
    equals(#sim.drawn, 0, "a new profile: FTL's welcome window is up, the mod stays silent")
    sim.click(900, 300)
    sim.renderMenu()
    equals(#sim.drawn, 0, "a click beside its choice leaves it up")
    sim.click(430, 379)
    sim.keyDown(13)
    sim.renderMenu()
    equals(#sim.drawn, 0, "just above its choice, or Enter: FTL does nothing, nor the mod")
    sim.click(400, 397)
    sim.renderMenu()
    check(#sim.drawn > 0, "its choice closes it: the panel shows")
    apMenuGuessReset()
    sim.renderMenu()
    check(#sim.drawn > 0, "the next launch knows the profile: no wait")
    -- In German the choice is a line higher and shorter.
    Hyperspace.metaVariables.ap_profile_seen = 0
    sim.gameLanguage = "de"
    apMenuGuessReset()
    sim.renderMenu()
    sim.click(450, 377)
    sim.renderMenu()
    equals(#sim.drawn, 0, "German: past the end of its shorter text, nothing")
    sim.click(400, 377)
    sim.renderMenu()
    check(#sim.drawn > 0, "German: on its text, the panel is back")
    sim.gameLanguage = language
    sim.officialLibrary = nil
    apMenuGuessReset()
end)

test("a check outside the seed is logged only once", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["ach:ACH_TEST"] = "A check" } })
    _G.apNetState.connected = true
    sim.clearLog()

    for _ = 1, 5 do
        equals(apSendCheck("sys:shields:2", "Shields 2"), false, "nothing goes out")
    end

    local count = 0
    for _, line in ipairs(sim.log) do
        if line:find("out of seed", 1, true) then count = count + 1 end
    end
    equals(count, 1,
        "otherwise every jump repeats the same line and the log becomes unreadable")

    _G.apNetState.connected = false
end)

test("tutorial: no check goes out, and the screen says so in big letters", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["ach:ACH_TEST"] = "A check" } })
    sim.tutorial = true
    sim.clearLog()

    equals(apSendCheck("ach:ACH_TEST", "A check"), false,
        "the tutorial sends nothing to the server")
    equals(apSendCheck("ach:ACH_AUTRE", "Another one"), false, "nor the next one")

    sim.renderGui()
    check(sim.drawnText(apT("tutorial.blocked")),
        "the banner is there without opening anything: it's the first thing you see")

    sim.pauseOpen = true
    sim.renderGui()
    check(not sim.drawnText(apT("tutorial.blocked")),
        "ESC opens the menu: the message clears to let it be read")
    sim.pauseOpen = false

    sim.tutorial = false
    sim.renderGui()
    check(not sim.drawnText(apT("tutorial.blocked")),
        "outside the tutorial, the screen is given back to the game")
    check(apSendCheck("ach:ACH_TEST", "A check"), "and the check goes out again")
end)

test("tutorial with the dashboard open: the banner goes on top", function()
    sim.startRun(true)
    sim.tutorial = true
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.renderGui()

    local bannerRow, panelRow
    for i, line in ipairs(sim.drawn) do
        if line:find(apT("tutorial.blocked"), 1, true) then bannerRow = i end
        if line:find(apUi.upper(apT("dash.close")), 1, true) then panelRow = i end
    end
    check(bannerRow ~= nil and panelRow ~= nil, "both are drawn")
    check(bannerRow > panelRow, "the banner comes last, so on top: it stays readable")

    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.tutorial = false
end)

test("the startup self-check leaves no fake seed and no active links", function()
    apContractResetForTesting()
    apDeathLinkConfigure({ enabled = false })
    apEnergyLinkConfigure({ enabled = false })
    _G.apTrapLink = _G.apTrapLink or {}
    _G.apTrapLink.enabled = false
    local ships = #((_G.apInventory or {}).ships or {})

    apRunIsolated(function()
        apApplySlotData({ contract = 1, kinds = { "ship" }, kinds_required = {}, seed_hash = 1234,
            items = {}, links = { death = { enabled = true }, energy = { enabled = true },
                                  trap = { enabled = true } } }, "")
        apInventory.ships[#apInventory.ships + 1] = "PLAYER_SHIP_FAKE"
    end)

    check(not apContractState.connected, "no seed is considered applied after the test")
    equals(apSeedFingerprint(), 0, "and no fake seed fingerprint stays in memory")
    check(not apDeathLink.enabled, "DeathLink stays off until a real seed activates it")
    check(not apEnergyLink.enabled, "so does EnergyLink")
    check(not (apTrapLink and apTrapLink.enabled), "and TrapLink")
    equals(#((_G.apInventory or {}).ships or {}), ships, "the inventory is the one from before")
end)

test("home screen: nothing is drawn on top of the ship selection", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.renderMenu()
    check(sim.drawnText(apT("connect.title")), "on the home screen, the panel is there")

    sim.hangarOpen = true
    sim.renderMenu()
    check(not sim.drawnText(apT("connect.title")), "at the hangar, it disappears")
    check(not sim.drawnText(apT("connect.keys")), "so does the shortcuts line")
end)

test("home screen: at the hangar, the keyboard goes back to the game", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.renderMenu()
    sim.hangarOpen = true
    sim.renderMenu()

    sim.type("Kestrel")
    equals(apConnectState().slot, "", "nothing is typed during ship selection")
end)

test("network: the scout passes a real vector, not a table", function()
    sim.startRun(true)
    apNetResetForTesting()
    apContractResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")

    local received = nil
    sim.net.client.ScoutLocations = function(_, names) received = names; return true end

    local json = '{"contract":1,"kinds":["filler"],"kinds_required":[],"items":{},'
        .. '"loc":{"shop:1":"Archipelago Shop 1","shop:2":"Archipelago Shop 2"},'
        .. '"shop":{"slots":2}}'
    sim.netEvent("connected", { name = "Navigator", extra = json })
    sim.tick(1)

    check(received ~= nil, "the scout did take place")
    check(type(received) ~= "table" or received.size ~= nil,
        "and it received a vector, not a bare table")
    equals(received:size(), 2, "with the seed's two slots")
end)

test("filler: an item whose delivery raises is retried, not dropped", function()
    apSoloResetForTesting()
    apInventoryClear()
    sim.startRun(true)
    apFillerResetForTesting()
    -- An arrival delivery left due by an earlier test would make one more attempt.
    sim.tick(1)
    local raising = true
    local restore = stub("apInventoryAdd", function()
        if raising then error("item not ready yet") end
        return true
    end)

    local delivered = 0
    local restoreNotify = stub("apNotifyItem", function() delivered = delivered + 1 end)

    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_ROCK", display = "Kestrel Cruiser Key" })
    sim.tick(130)
    check(not shownKey("item.failed"), "the failure isn't declared on the first attempt")

    raising = false
    sim.tick(130)
    restoreNotify()
    restore()

    equals(delivered, 1, "the item is delivered on the second pass, it wasn't lost")
    check(not shownKey("item.failed"), "and no failure was announced")
end)

test("filler: an item that always raises eventually gets reported, instead of looping", function()
    sim.startRun(true)
    apFillerResetForTesting()
    local restore = stub("apInventoryAdd", function() error("permanent fault") end)

    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_ROCK", display = "Kestrel Cruiser Key" })
    sim.tick(400)
    restore()

    check(shownKey("item.failed"), "after three attempts, the player is warned")
end)

test("home screen: auto-connect remembers, and triggers only once", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.durable = { ap_autoconnect = "1" }
    sim.net.last = { uri = "localhost:38281", slot = "Navigator" }

    local attempts = 0
    local restore = stub("apNetConnect", function() attempts = attempts + 1; return true end)
    sim.renderMenu()
    sim.renderMenu()

    sim.hangarOpen = true
    sim.renderMenu()
    sim.hangarOpen = false
    sim.renderMenu()
    restore()

    equals(attempts, 1, "a single attempt per session, even coming back from the hangar")
end)

test("home screen: the auto-connect switch survives a crash", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.durable = {}
    sim.meta = {}
    sim.net.last = { uri = "localhost:38281", slot = "Navigator" }

    sim.renderMenu()
    local auto = apConnectAreaForTesting("auto")
    sim.click(auto.x + 4, auto.y + 4)
    check(sim.durable["ap_autoconnect"] == "1",
        "the switch goes into the module's memory, not just the FTL profile")

    sim.meta = {}
    apConnectResetForTesting()
    local attempts = 0
    local restore = stub("apNetConnect", function() attempts = attempts + 1; return true end)
    sim.renderMenu()
    restore()

    equals(attempts, 1, "on the next launch it reconnects, whether the FTL profile is empty or not")
    sim.durable = {}
end)

test("home screen: without the switch, nothing connects on its own", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.durable = {}
    sim.net.last = { uri = "localhost:38281", slot = "Navigator" }

    local attempts = 0
    local restore = stub("apNetConnect", function() attempts = attempts + 1; return true end)
    sim.renderMenu()
    restore()

    equals(attempts, 0, "the game doesn't connect behind the player's back")
end)

test("home screen: with no slot remembered, auto-connect attempts nothing", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.durable = { ap_autoconnect = "1" }
    sim.net.last = { uri = "", slot = "" }

    local attempts = 0
    local restore = stub("apNetConnect", function() attempts = attempts + 1; return true end)
    sim.renderMenu()
    restore()

    equals(attempts, 0, "nothing to attempt as long as no connection has succeeded")
end)

test("inventory: clearing it doesn't destroy the template it relies on", function()
    apInventoryClear()

    check(type(_G.apInventory.ships) == "table", "the ships still exist")
    check(type(_G.apInventory.systemCaps) == "table", "so do the caps")
    check(type(_G.apInventory.startingUpgrades) == "table", "so do the starting bonuses")

    apInventoryClear()
    apInventoryClear()
    check(type(_G.apInventory.systemCaps) == "table", "even after three clears")

    equals(apInventoryAdd({ kind = "cap", sys = "shields", n = 1 }), true,
        "a system cap gets applied")
    equals(apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" }), true,
        "and so does a ship key")

    _G.apInventory.systemCaps = nil
    _G.apInventory.ships = nil
    equals(apInventoryAdd({ kind = "cap", sys = "engines", n = 1 }), true,
        "a gutted inventory is rebuilt rather than refusing the item")
    equals(_G.apInventory.systemCaps.engines, 2, "and the cap is indeed applied: 1 + the received item")
    check(sim.logged("MOD BUG"), "and the mod says it's ITS fault, not the server's")
end)

test("inventory: the FIRST cap item really raises the cap", function()
    apInventoryClear()

    equals(apSystemCap("doors"), 1, "at first, a system is capped at 1")
    apInventoryAdd({ kind = "cap", sys = "doors", n = 1 })
    equals(apSystemCap("doors"), 2, "the FIRST copy raises it to 2")
    apInventoryAdd({ kind = "cap", sys = "doors", n = 1 })
    equals(apSystemCap("doors"), 3, "and the next one to 3")
end)

test("deathlink: restarting a run kills no one", function()
    sim.startRun(true)
    apDeathLinkConfigure({ enabled = true, trigger = "both" })
    sim.tick(60)

    local deaths = 0
    local restore = stub("apNetSendDeath", function() deaths = deaths + 1; return true end)

    sim.started = false
    sim.player.vCrewList = sim.vector({})
    sim.tick(120)
    restore()

    equals(deaths, 0, "no death is sent outside a run")
end)

test("deathlink: DURING a run, a crew member dying does go out over the link", function()
    sim.startRun(true)
    apDeathLinkConfigure({ enabled = true, trigger = "both" })
    sim.tick(60)

    local deaths = 0
    local restore = stub("apNetSendDeath", function() deaths = deaths + 1; return true end)
    sim.player.vCrewList[0].bDead = true
    sim.tick(60)
    restore()

    check(deaths >= 1, "a crew member's death does go out (" .. deaths .. ")")
end)

test("systems: an original maximum of 1 is never trusted", function()
    sim.startRun(true)
    apInventoryClear()
    apInventoryAdd({ kind = "cap", sys = "doors", n = 1 })

    local doors = sim.constructSystem("doors", 1, 0)
    doors.maxLevel = 1
    sim.player.vSystemList:push_back(doors)
    apApplySystemRules()
    equals(doors.maxLevel, 1, "nothing is set in stone while the value isn't believable")

    doors.maxLevel = 3
    apApplySystemRules()
    equals(doors.maxLevel, 2, "the Archipelago cap then applies: 2, not 1")
end)

test("delivery: a cap received AT THE MENU is applied before the run starts", function()
    sim.started = false
    apFillerResetForTesting()
    apInventoryClear()

    apQueueItem({ kind = "cap", sys = "doors", n = 1, display = "Progressive Door System" })
    apQueueItem({ kind = "ship", bp = "PLAYER_SHIP_ROCK", display = "Rock Cruiser Key" })
    apQueueItem({ kind = "filler", res = "scrap", n = 25, display = "25 Scrap" })
    drain(3)

    equals(_G.apSystemCap("doors"), 2, "the cap is applied without waiting for the run")
    equals(#_G.apInventory.ships, 1, "so is the ship key: the hangar will see it")
    equals(#_G.apFillerPendingForTesting(), 1,
        "the scrap, though, waits for a ship to pour into")
end)

test("delivery: outside a run, scrap isn't poured into the void", function()
    sim.started = false
    apFillerResetForTesting()

    apQueueItem({ kind = "filler", res = "fuel", n = 5, display = "5 Fuel" })
    drain(3)
    equals(#_G.apFillerPendingForTesting(), 1, "it stays queued")

    sim.startRun(true)
    drain(3)
    equals(#_G.apFillerPendingForTesting(), 0, "and goes out as soon as the run starts")
end)

test("systems: the mod doesn't trap itself with its own cap from one run to the next", function()
    sim.startRun(true)
    apInventoryClear()

    local doors = sim.constructSystem("doors", 1, 0)
    doors.maxLevel = 3
    sim.player.vSystemList:push_back(doors)
    apApplySystemRules()
    equals(doors.maxLevel, 1, "with no item, the mod caps at 1")

    sim.startRun(true)
    apInventoryAdd({ kind = "cap", sys = "doors", n = 1 })
    apApplySystemRules()

    equals(doors.maxLevel, 2, "the mod remembers the game allows 3, and applies 2")
end)

test("menu: the summary counts UNLOCKED systems, not the game's sixteen", function()
    apContractResetForTesting()
    apInventoryClear()
    applySeed({})
    sim.renderMenu()
    check(not sim.drawnText("16 / 16"), "an empty inventory doesn't announce sixteen systems")

    apInventoryAdd({ kind = "cap", sys = "cloaking", n = 1 })
    sim.renderMenu()
    check(sim.drawnText("0 / 16") or sim.drawnText("0/16"),
        "a level without its blueprint unlocks nothing: " .. table.concat(sim.drawn, " | "))

    apInventoryAdd({ kind = "cap", sys = "shields", n = 0 })
    apInventoryAdd({ kind = "cap", sys = "engines", n = 0 })
    sim.renderMenu()
    check(sim.drawnText("2 / 16") or sim.drawnText("2/16"),
        "two blueprints, two unlocked out of sixteen: " .. table.concat(sim.drawn, " | "))
end)

test("seed: changing seed asks the question, and only once", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.net.last = { uri = "", slot = "" }

    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })

    sim.quitCalled = false
    check(apSeedChangeLeftovers(), "the mod knows an orphaned progress is left")
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("reset.yes"))), "the question is shown on screen")

    local requests = 0
    local restore = stub("apNetRequestProfileReset", function()
        requests = requests + 1
        return true
    end)
    local clickY = nil
    for y = 150, 400 do
        sim.click(640 - 200, y)
        if requests > 0 then clickY = y break end
    end
    restore()

    equals(requests, 1, "a click on 'yes' makes the request (y = " .. tostring(clickY) .. ")")
    check(sim.quitCalled, "and the game closes itself, so the launcher can clean up")
    check(not apSeedChangeLeftovers(), "and the question is closed")
    sim.renderMenu()
    check(not sim.drawnText(apT("reset.yes")), "it doesn't come back on the next pass")
end)

test("seed: clearing progress keeps the auto-connect setting", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.durable = { ap_autoconnect = "1", ap_seed_tag = "4242", ap_items_done = "7" }
    sim.net.last = { uri = "localhost:38281", slot = "Navigator" }

    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })

    sim.quitCalled = false
    sim.renderMenu()
    local restore = stub("apNetRequestProfileReset", function() return true end)
    for y = 150, 400 do
        sim.click(640 - 200, y)
        if sim.quitCalled then break end
    end
    restore()

    check(sim.quitCalled, "the player did click yes")
    equals(sim.durable["ap_autoconnect"], "1",
        "clearing progress doesn't clear the connection preference")
    equals(sim.durable["ap_seed_tag"], "0", "the old seed's fingerprint is forgotten")
    equals(sim.durable["ap_items_done"], "0", "and so is the counter of items already received")
    sim.durable = {}
    apConnectResetForTesting()
end)

test("seed: the first seed asks nothing", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()

    applySeed({ seed_hash = "seed-A" })
    check(not apSeedChangeLeftovers(), "no question on a first seed")
end)

test("home screen: TAB moves to the next field, in a loop", function()
    onTheHomeScreen()
    equals(apConnectState().focus, 3, "starts on the slot")
    sim.keyDown(Defines.SDL.KEY_TAB)
    equals(apConnectState().focus, 4, "then the password")
    sim.keyDown(Defines.SDL.KEY_TAB)
    equals(apConnectState().focus, 1, "then back to the address")
end)

test("home screen: the port only accepts digits", function()
    onTheHomeScreen()
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.keyDown(Defines.SDL.KEY_TAB)
    equals(apConnectState().focus, 2, "we are indeed on the port")
    for _ = 1, 5 do sim.keyDown(Defines.SDL.KEY_BACKSPACE) end
    sim.type("12ab34")
    equals(apConnectState().port, "1234", "letters are refused, digits go through")
end)

test("home screen: clicking a field gives it focus", function()
    onTheHomeScreen()
    local found = false
    for y = apHomeStackTop(), 700 do
        sim.click(200, y)
        if apConnectState().focus == 1 then found = true; break end
    end
    check(found, "a click inside the address box gives it focus")
end)

test("home screen: with no slot name, the panel says so and calls no one", function()
    onTheHomeScreen()
    local calls = 0
    local restore = stub("apNetConnect", function() calls = calls + 1; return true end)
    apConnectNow()
    restore()

    equals(calls, 0, "no connection is opened without a slot")
    equals(apConnectState().message, apT("connect.need_slot"), "and it says why")
end)

test("home screen: the button sends address, port and slot to the network module", function()
    onTheHomeScreen()
    sim.type("Navigator")

    local received = nil
    local restore = stub("apNetConnect", function(uri, slot, password)
        received = { uri = uri, slot = slot, password = password }
        return true
    end)
    apConnectNow()
    restore()

    equals(received.uri, "archipelago.gg:38281", "the address carries the port")
    equals(received.slot, "Navigator", "and the slot is the one that was typed")
end)

test("home screen: with no network module, a click on Connect opens the window that blames the mod", function()
    onTheHomeScreen()
    sim.type("Navigator")
    local restore = stub("apNetConnect", function() return false end)
    apConnectNow()
    restore()
    check(apConnectQuestionOpen(), "the explanation is open over the home screen")
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("connect.no_module.title"))), "it names the real cause in its title")
    local ok = apConnectAreaForTesting("moduleOk")
    sim.click(ok.x + 10, ok.y + 10)
    check(not apConnectQuestionOpen(), "OK closes it")
end)

test("home screen: without the network module, a window says what to copy where, in every language", function()
    onTheHomeScreen()
    sim.renderMenu()
    check(not sim.drawnText(apUi.upper(apT("connect.no_module.title"))), "with the module, nothing about it")
    local present = sim.net.present
    sim.net.present = false
    apConnectResetForTesting()
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("connect.no_module.title"))), "the problem is named before any click")
    for _, key in ipairs({ "home.module.why", "home.module.step2", "home.module.step3", "home.module.demo" }) do
        check(sim.drawnParagraph(apT(key)), key .. " is written whole")
    end
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        sim.renderMenu()
        local box = apConnectAreaForTesting("module")
        check(box.y >= 10 and box.y + box.h <= 710, code .. ": the window fits the screen")
        for _, key in ipairs({ "home.module.why", "home.module.step1", "home.module.step2", "home.module.step3",
                               "home.module.step4", "home.module.demo" }) do
            check(sim.drawnParagraph(apT(key)), code .. ": " .. key .. " written whole")
        end
        for _, draw in ipairs(sim.draws) do
            if draw.y >= box.y and draw.y < box.y + box.h and draw.x >= box.x then
                check(draw.x + (draw.maxWidth or 0) <= box.x + box.w - 20, code .. ": " .. draw.text .. " stays inside")
            end
        end
    end
    apLangSet("en", "test")
    local ok = apConnectAreaForTesting("moduleOk")
    sim.click(ok.x + 10, ok.y + 10)
    sim.renderMenu()
    check(not apConnectQuestionOpen(), "once closed it stays closed")
    check(sim.drawnText(apT("connect.no_module.title")), "and a red line in the panel keeps the problem in sight")
    local line = apConnectAreaForTesting("message")
    sim.click(line.x + 10, line.y + 6)
    check(apConnectQuestionOpen(), "a click on that line opens the explanation again")
    local demo = apConnectAreaForTesting("moduleDemo")
    local started = 0
    local restore = stub("apSoloStart", function() started = started + 1 end)
    sim.click(demo.x + 10, demo.y + 10)
    restore()
    equals(started, 1, "its demo mode button starts demo mode, which needs no module")
    _G.apSoloEnabled = true
    sim.renderMenu()
    check(not apConnectQuestionOpen() and not sim.drawnText(apT("connect.no_module.title")),
        "demo mode needs no module: not said then")
    _G.apSoloEnabled = nil
    sim.net.present = present
end)

test("home screen: without Hyperspace.ftl in the game, a window says how to add it, in every language", function()
    onTheHomeScreen()
    sim.renderMenu()
    check(not apConnectQuestionOpen(), "with Hyperspace's texts in the game, nothing about it")
    local text = sim.gameTexts.confirm_report_crash
    sim.gameTexts.confirm_report_crash = nil
    apConnectResetForTesting()
    sim.renderMenu()
    check(apConnectQuestionOpen(), "the window is open before any click")
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        sim.renderMenu()
        local box = apConnectAreaForTesting("module")
        check(box.y >= 10 and box.y + box.h <= 710, code .. ": the window fits the screen")
        check(sim.drawnText(apUi.upper(apT("connect.no_data.title"))), code .. ": its title names the cause")
        for _, key in ipairs({ "home.data.why", "home.module.step1", "home.data.step2", "home.module.step2",
                               "home.module.step3", "home.module.step4" }) do
            check(sim.drawnParagraph(apT(key)), code .. ": " .. key .. " written whole")
        end
    end
    apLangSet("en", "test")
    sim.renderMenu()
    check(not sim.drawnParagraph(apT("home.module.demo")), "demo mode would not fix it: not offered")
    local ok = apConnectAreaForTesting("moduleOk")
    sim.click(ok.x + 10, ok.y + 10)
    sim.renderMenu()
    check(not apConnectQuestionOpen(), "once closed it stays closed")
    check(sim.drawnText(apT("connect.no_data.title")), "and a red line in the panel keeps it in sight")
    local line = apConnectAreaForTesting("message")
    sim.click(line.x + 10, line.y + 6)
    check(apConnectQuestionOpen(), "a click on that line opens the window again")
    ok = apConnectAreaForTesting("moduleOk")
    sim.click(ok.x + 10, ok.y + 10)
    apConnectNow()
    sim.renderMenu()
    check(sim.drawnParagraph(apT("connect.need_slot")), "connecting still works, its message replaces the line")
    check(not sim.drawnText(apT("connect.no_data.title")), "and the line gives it the room")
    sim.gameTexts.confirm_report_crash = text
    apConnectResetForTesting()
end)

test("home screen: in every language, no word of the panel is cut, connected or not", function()
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        onTheHomeScreen()
        local restoreSaves = stub("apSavesSupported", function() return true end)
        sim.renderMenu()
        restoreSaves()
        local cut = nil
        for _, draw in ipairs(sim.draws) do
            if draw.text and draw.text:find("...", 1, true) and draw.x < 410 then cut = draw.text end
        end
        check(cut == nil, code .. ": form drawn whole" .. (cut and (" (" .. cut .. ")") or ""))
        local saves = apConnectAreaForTesting("saves")
        local button = apConnectAreaForTesting("button")
        check(sim.drawnText(apUi.upper(apT("saves.button"))), code .. ": with SAVES among the buttons")
        check(saves.w <= 0 or not (saves.y == button.y and saves.x < button.x + button.w),
            code .. ": SAVES does not sit on CONNECT")
        _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
        applySeed({ goal = { kind = "victories", count = 5, archives = 10 } })
        apLangSet(code, "test")
        restoreSaves = stub("apSavesSupported", function() return true end)
        sim.renderMenu()
        restoreSaves()
        check(sim.drawnText(apUi.upper(apT("saves.button"))), code .. ": SAVES in the status window too")
        cut = nil
        for _, draw in ipairs(sim.draws) do
            if draw.text and draw.text:find("...", 1, true) and draw.x < 410 then cut = draw.text end
        end
        check(cut == nil, code .. ": status drawn whole" .. (cut and (" (" .. cut .. ")") or ""))
        apContractResetForTesting()
    end
    apLangSet("en", "test")
end)

test("home screen under Multiverse: the seed's line goes on to a second line, SAVES keeps clear of the frame", function()
    local game = _G.apGameName
    _G.apGameName = "FTL Multiverse"
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")
        onTheHomeScreen()
        _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = { shields = 2, engines = 1 },
                           shopAvailability = {} }
        applySeed({ goal = { kind = "victories", count = 5 } })
        apLangSet(code, "test")
        local restoreSaves = stub("apSavesSupported", function() return true end)
        sim.renderMenu()
        local cut, levels = nil, false
        local wanted = apT("hud.summary.start_levels", { levels = 3 })
        for _, draw in ipairs(sim.draws) do
            if draw.text and draw.text:find("...", 1, true) and draw.x < 410 then cut = draw.text end
            if draw.text and draw.text:find(wanted, 1, true) then levels = true end
        end
        check(cut == nil, code .. ": nothing of the seed's line is cut" .. (cut and (" (" .. cut .. ")") or ""))
        check(levels, code .. ": the start levels are written whole")
        restoreSaves()
        apContractResetForTesting()
    end
    apLangSet("en", "test")

    -- A line longer than the window, as French in Multiverse's wider font: whole pieces, over two lines.
    onTheHomeScreen()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ goal = { kind = "victories", count = 5 } })
    local pieces = { "12 vaisseaux reçus", "16/16 systèmes débloqués", "+12 niveaux au départ" }
    local restoreParts = stub("apSeedSummaryParts", function() return pieces end)
    sim.renderMenu()
    restoreParts()
    local whole, cutLine = 0, nil
    for _, draw in ipairs(sim.draws) do
        if draw.text and draw.x < 410 then
            for _, piece in ipairs(pieces) do
                if draw.text:find(piece, 1, true) then whole = whole + 1 end
            end
            if draw.text:find("...", 1, true) then cutLine = draw.text end
        end
    end
    check(cutLine == nil, "a long seed line is not cut" .. (cutLine and (" (" .. cutLine .. ")") or ""))
    equals(whole, #pieces, "every piece written whole, the last ones on the next line")
    apContractResetForTesting()

    -- Words too wide for one line (Multiverse's button font is wider than the simulator's): one under the other,
    -- the second clear of the frame below.
    onTheHomeScreen()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ goal = { kind = "victories", count = 5 } })
    local restoreSaves = stub("apSavesSupported", function() return true end)
    local fits = apUi.menuRowFits
    apUi.menuRowFits = function(labels, w)
        if #labels > 1 then return false end
        return fits(labels, w)
    end
    local leave, saves = apConnectAreaForTesting("leave"), apConnectAreaForTesting("savesStatus")
    local well = apConnectAreaForTesting("statusWell")
    apUi.menuRowFits = fits
    restoreSaves()
    check(saves.y >= leave.y + leave.h + 8, "SAVES under DISCONNECT, with room between them")
    check(saves.y + saves.h <= well.y + well.h - 18, "and clear of the bottom of the window")
    apContractResetForTesting()
    _G.apGameName = game
end)

test("home screen: a click on the logo folds the window away, a second one brings it back", function()
    onTheHomeScreen()
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("connect.title"))), "the form is there at first")
    local title = apHomeTitleArea()
    sim.click(title.x + title.w / 2, title.y + title.h / 2)
    sim.renderMenu()
    check(not sim.drawnText(apUi.upper(apT("connect.title"))), "folded: no window under the logo")
    check(sim.drawnText(apT("dash.status.noseed")), "only one line of state under the name")
    sim.type("Navigator")
    equals(apConnectState().slot, "", "folded, typing goes to the game, not to a hidden field")
    sim.click(title.x + title.w / 2, title.y + title.h / 2)
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("connect.title"))), "a second click brings the form back")
end)

test("home screen: once connected, the goal shows its victories and Archives as two gauges", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ goal = { kind = "victories", count = 3, archives = 4 } })
    sim.renderMenu()
    check(sim.drawnText(apT("hud.goal", { n = 3 })), "the goal itself, without a Goal: before it")
    check(sim.drawnText(apT("home.goal.victories")), "a gauge for the victories")
    check(sim.drawnText(apT("home.goal.archives")), "and one for the Archives")
    check(sim.drawnText(apT("dash.fraction", { done = 0, total = 4 })), "with its count")
    check(sim.drawnParagraph(apT("home.goal.archives.what")), "and what Archives are, while some are missing")
    check(not sim.drawnText("TAB"), "no key help on the home screen once connected")
end)

test("home screen: the password isn't shown and isn't logged", function()
    onTheHomeScreen()
    sim.type("Navigator")
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.type("hunter2")
    equals(apConnectState().password, "hunter2", "the field does retain the input")

    local restore = stub("apNetConnect", function() return true end)
    apConnectNow()
    restore()

    sim.renderMenu()
    check(not sim.drawnText("hunter2"), "the field displays as stars, never in plain text")
    check(not sim.shown("hunter2"), "and no notification repeats it")
    for _, line in ipairs(sim.log) do
        check(not line:find("hunter2", 1, true), "and nothing in the log: " .. line)
    end
end)

test("home screen: the panel clears as soon as a run is loaded", function()
    onTheHomeScreen()
    sim.renderMenu()
    check(sim.drawnText(apT("connect.title")),
        "the panel is there as long as no seed is loaded")

    applySeed({})
    sim.renderMenu()
    check(not sim.drawnText(apT("connect.title")),
        "and it disappears once the run is loaded")
end)

test("home screen: the shortcuts are written on screen", function()
    onTheHomeScreen()
    sim.renderMenu()
    check(sim.drawnParagraph(apT("connect.keys")), "the shortcuts line is drawn")
end)

test("home screen: typing doesn't hijack the keyboard during a run", function()
    onTheHomeScreen()
    sim.startRun(true)
    sim.type("abc")
    equals(apConnectState().slot, "", "nothing is typed outside the home screen")
end)

test("shop: after solo mode, a real game shows who each package is for", function()
    apNetResetForTesting()
    if not apSoloStart() then return end
    apSoloStop()
    connectWithShop(2)
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })
    sim.netEvent("scout", { name = "Archipelago Shop 2", sender = "Axel",
        extra = "Roll Fragment", value = 2 })
    sim.tick(1)
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data, "Berserker", "not FOR YOU left over from solo")
    equals(sim.rarityFor("AP_GIFT_2", 0).shortTitle.data, "Axel", "for every package")
    apNetResetForTesting()
end)

test("shop: joining a real game while solo mode is still on leaves solo behind", function()
    apNetResetForTesting()
    if not apSoloStart() then return end
    connectWithShop(2)
    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Berserker",
        extra = "Seashell", value = 1 })
    sim.netEvent("scout", { name = "Archipelago Shop 2", sender = "Axel",
        extra = "Roll Fragment", value = 2 })
    sim.tick(1)
    check(not _G.apSoloEnabled, "solo mode is off once a real seed is loaded")
    apSendCheck("shop:2", "Archipelago Shop 2")
    equals(sim.rarityFor("AP_GIFT_1", 0).shortTitle.data, "Berserker",
        "a check does not restock the shop with solo packages marked FOR YOU")
    apNetResetForTesting()
end)

test("solo: starting it cancels a reconnection still pending from a lost server", function()
    apNetResetForTesting()
    connectWithShop(1)
    sim.netEvent("disconnected", {})
    sim.net.connected = false
    sim.tick(1)
    local before = sim.netCalls("Connect")
    if not apSoloStart() then return end
    sim.tick(60 * 70)
    equals(sim.netCalls("Connect"), before, "no reconnection comes to load the old seed over solo")
    check(_G.apSoloEnabled, "solo stays on")
    apSoloStop()
    apNetResetForTesting()
end)

test("goal: a victory with a layout left out of the seed does not count", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 1 }, layouts = { "PLAYER_SHIP_HARD" } })
    local sent = 0
    local restore = stub("apNetSendGoal", function() sent = sent + 1 end)
    apVictoryWith("PLAYER_SHIP_ROCK")
    equals(apGoalProgress().done, 0, "the Rock is not in the seed")
    check(shownKey("goal.layout_outside"), "and the player is told why")
    apVictoryWith("PLAYER_SHIP_HARD")
    equals(sent, 1, "the Kestrel is")
    restore()
end)

test("goal: a seed that does not list its layouts counts them all", function()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 1 } })
    apVictoryWith("PLAYER_SHIP_ROCK")
    equals(apGoalProgress().done, 1, "every layout is in")
end)

local function layoutSeed(collect)
    local loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship",
                  ["ach:ACH_TOUGH_SHIP"] = "Kestrel Cruiser: Tough Little Ship",
                  ["PLAYER_SHIP_HARD:sys:teleporter"] = "Kestrel Cruiser: Install Crew Teleporter",
                  ["PLAYER_SHIP_CIRCLE:sys:teleporter"] = "Engi Cruiser: Install Crew Teleporter",
                  ["PLAYER_SHIP_HARD:fight:1"] = "Kestrel Cruiser: Fight 1 won",
                  ["PLAYER_SHIP_HARD:fight:2"] = "Kestrel Cruiser: Fight 2 won",
                  ["PLAYER_SHIP_CIRCLE:fight:1"] = "Engi Cruiser: Fight 1 won" }
    for sector = 2, 8 do
        loc["PLAYER_SHIP_HARD:sector:" .. sector] = "Kestrel Cruiser A: Reach sector " .. sector
    end
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ goal = { kind = "victories", count = 3 }, loc = loc,
                options = { victory_collects_layout = collect } })
    sim.startRun(true)
    sim.starMap.worldLevel = 1
    sim.jumpArrive()
end

test("victory: the layout's sector checks still due go out with it", function()
    layoutSeed(1)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:sector:2"), "sector 2 was reached")
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:sector:5"), "sector 5 not yet")
    apOnRunEnd("victory")
    for sector = 3, 8 do
        check(apCheckAlreadySent("PLAYER_SHIP_HARD:sector:" .. sector), "sector " .. sector .. " collected")
    end
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:victory"), "and the victory")
    check(not sim.logged("out of seed"), "sector 1 is not in the seed and is not tried")
    sim.starMap.worldLevel = 0
end)

test("victory: with everything, the ship's achievements and system checks go out too", function()
    layoutSeed(2)
    apOnRunEnd("victory")
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:sector:8"), "the sectors as before")
    check(apCheckAlreadySent("ach:ACH_TOUGH_SHIP"), "the Kestrel's achievement")
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:sys:teleporter"), "the Kestrel's system check")
    check(not apCheckAlreadySent("PLAYER_SHIP_CIRCLE:sys:teleporter"), "another ship's stays due")
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1") and apCheckAlreadySent("PLAYER_SHIP_HARD:fight:2"),
        "the Kestrel's fight checks")
    check(not apCheckAlreadySent("PLAYER_SHIP_CIRCLE:fight:1"), "and not the Engi's")
    sim.starMap.worldLevel = 0
end)

test("victory: sectors only leaves the achievements due", function()
    layoutSeed(1)
    apOnRunEnd("victory")
    check(not apCheckAlreadySent("ach:ACH_TOUGH_SHIP"), "the achievement stays due")
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "and so do the fights")
    sim.starMap.worldLevel = 0
end)

test("victory: without the option only the victory goes out", function()
    layoutSeed(0)
    apOnRunEnd("victory")
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:sector:5"), "sector 5 stays due")
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:victory"), "the victory goes out")
    sim.starMap.worldLevel = 0
end)

local function sectorShop(sectors)
    local gifts = {}
    for slot = 1, 14 do
        gifts[#gifts + 1] = { location = "shop:" .. slot, slot = "Nina", item = "Item " .. slot,
                              kind = "useful", cost = 30 }
    end
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {}, sectors = sectors })
    _G.apShopSlotCount = 14
    apShopGiftsResetForTesting()
    apShopGiftsConfigure(gifts)
end

local function shownItems()
    local shown = {}
    for rank = 1, 12 do
        local text = sim.rarityFor("AP_GIFT_" .. rank, 0).description.data or ""
        local item = text:match("^(Item %d+)")
        if item then shown[#shown + 1] = item end
    end
    return table.concat(shown, ",")
end

test("shop by sector: an Archipelago beacon only sells the packages of its sector", function()
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sectorShop(7)
    equals(shownItems(), "Item 1,Item 8", "sector 1 sells slots 1 and 8")
    sim.starMap.worldLevel = 3
    sim.jumpArrive()
    equals(shownItems(), "Item 4,Item 11", "sector 4 sells slots 4 and 11")
    sim.starMap.worldLevel = 6
    sim.jumpArrive()
    equals(shownItems(), "Item 7,Item 14", "sector 7 sells slots 7 and 14")
    sim.starMap.worldLevel = 0
end)

test("shop by sector: an event only hands out a package from a sector already reached", function()
    sim.startRun(true)
    sim.starMap.worldLevel = 1
    sectorShop(7)
    local offered = {}
    for _, gift in ipairs(apShopGiftPeekMany(20)) do offered[#offered + 1] = gift.item end
    equals(table.concat(offered, ","), "Item 1,Item 2,Item 8,Item 9", "sectors 1 and 2 only")
    check(apShopGiftGiveAt("shop:6") == nil, "a sector 6 package waits")
    sim.starMap.worldLevel = 0
end)

local function shopOf(slots, config)
    local gifts = {}
    for _, slot in ipairs(slots) do
        gifts[#gifts + 1] = { location = "shop:" .. slot, slot = "Nina", item = "Item " .. slot,
                              kind = "useful", cost = 30 }
    end
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {}, sectors = config.sectors })
    _G.apShopConfig.owners = config.owners
    _G.apShopConfig.per = config.per
    _G.apShopSlotCount = 14
    apShopGiftsResetForTesting()
    apShopGiftsConfigure(gifts)
end

local function firstSlotText()
    return sim.rarityFor("AP_GIFT_1", 0).description.data
end

test("shop: an empty slot says the next packages are sold in a later sector", function()
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    shopOf({ 3, 10 }, { sectors = 7 })
    local reason, params = apShopEmptyReason()
    equals(reason, "sector", "nothing for sector 1")
    equals(params.n, 3, "the next ones are in sector 3")
    equals(firstSlotText(), apT("shop.slot.sector.body", { n = 3 }), "and the slot says so")
end)

test("shop: an empty slot says the packages left belong to sectors already passed", function()
    sim.startRun(true)
    sim.starMap.worldLevel = 4
    shopOf({ 3, 10 }, { sectors = 7 })
    equals(apShopEmptyReason(), "later", "sector 3 is behind: next run")
    equals(firstSlotText(), apT("shop.slot.later.body"), "and the slot says so")
    sim.starMap.worldLevel = 0
end)

test("shop: an empty slot names the ship that sells the packages left", function()
    sim.startRun(true)
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD"
    shopOf({ 2 }, { owners = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_CIRCLE" }, per = "per_class" })
    local reason, params = apShopEmptyReason()
    equals(reason, "ship", "slot 2 belongs to the second ship")
    check(params.ship ~= nil and params.ship ~= "", "a ship is named: " .. tostring(params.ship))
end)

test("shop: an empty slot says the server has not answered yet, and only then that all is sold", function()
    sim.startRun(true)
    shopOf({ 1 }, {})
    apSendCheck("shop:1", "test")
    local restore = stub("apShopWaiting", function() return true end)
    equals(apShopEmptyReason(), "waiting", "while the scout is pending")
    restore()
    equals(apShopEmptyReason(), "empty", "every package gone: really empty")
end)

test("shop without sectors: every beacon sells from the whole shop", function()
    sim.startRun(true)
    sim.starMap.worldLevel = 3
    sectorShop(nil)
    equals(shownItems(), "Item 1,Item 2,Item 3", "the first packages, whatever the sector")
    sim.starMap.worldLevel = 0
end)

test("systemsanity per ship: the system goes out under the ship's name too", function()
    sim.startRun(true)
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD_2"
    applySeed({ loc = {
        ["PLAYER_SHIP_HARD:sys:shields"] = "Kestrel Cruiser: Install Shields",
    } })
    sim.clearLog()
    sim.jumpArrive(sim.player)
    check(sim.logged("CHECK PLAYER_SHIP_HARD:sys:shields"), "the Kestrel B counts for the Kestrel")
    check(not sim.logged("PLAYER_SHIP_HARD:sys:engines"), "a system without a check for this ship is not tried")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD"
end)

local function ownedShop(sectors, owners, per)
    local gifts = {}
    for slot = 1, 14 do
        gifts[#gifts + 1] = { location = "shop:" .. slot, slot = "Nina", item = "Item " .. slot,
                              kind = "useful", cost = 30 }
    end
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {}, sectors = sectors,
                      owners = owners, per = per })
    _G.apShopSlotCount = 14
    apShopGiftsResetForTesting()
    apShopGiftsConfigure(gifts)
end

test("shop per ship: a package is only sold while flying its ship", function()
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD_2"
    ownedShop(7, { "PLAYER_SHIP_HARD", "PLAYER_SHIP_ROCK" }, "per_class")
    equals(shownItems(), "Item 1", "the Kestrel B sells the Kestrel's package of sector 1")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_ROCK"
    sim.jumpArrive()
    equals(shownItems(), "Item 8", "the Rock sells its own")
    local offered = {}
    for _, gift in ipairs(apShopGiftPeekMany(20)) do offered[#offered + 1] = gift.item end
    equals(table.concat(offered, ","), "Item 8", "and events hand out the Rock's packages only")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD"
end)

test("shop per layout: the Kestrel A and B each have their packages", function()
    sim.startRun(true)
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD_2"
    ownedShop(nil, { "PLAYER_SHIP_HARD", "PLAYER_SHIP_HARD_2" }, "per_layout")
    equals(shownItems(), "Item 2,Item 4,Item 6,Item 8,Item 10,Item 12,Item 14", "the B's packages")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD"
    sim.jumpArrive()
    equals(shownItems(), "Item 1,Item 3,Item 5,Item 7,Item 9,Item 11,Item 13", "the A's packages")
end)

test("inventory: an upgrade for one ship only raises that ship's cap", function()
    sim.startRun(true)
    apInventoryClear()
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD_3"
    local before = _G.apSystemCap("shields")
    apQueueItem({ kind = "cap", sys = "shields", n = 1, ship = "PLAYER_SHIP_HARD",
                  display = "Kestrel Cruiser: Progressive Shields" })
    apQueueItem({ kind = "cap", sys = "shields", n = 1, ship = "PLAYER_SHIP_ROCK",
                  display = "Rock Cruiser: Progressive Shields" })
    drain()
    equals(_G.apSystemCap("shields"), before + 1, "the Kestrel C gets the Kestrel's upgrade only")
    equals(_G.apInventory.systemCaps.shields, nil, "the shared cap does not move")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_ROCK"
    equals(_G.apSystemCap("shields"), before + 1, "the Rock gets its own")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_MANTIS"
    equals(_G.apSystemCap("shields"), before, "a third ship gets nothing")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD"
end)

test("contract: an upgrade for one ship keeps its ship on the way to the inventory", function()
    sim.startRun(true)
    apInventoryClear()
    applySeed({ items = { ["Rock Cruiser: Progressive Shields"] = { k = "cap", sys = "shields",
                                                                     ship = "PLAYER_SHIP_ROCK" } } })
    apReceiveItem("Rock Cruiser: Progressive Shields", "Captain", false, 1)
    drain()
    equals(((_G.apInventory.shipCaps or {}).PLAYER_SHIP_ROCK or {}).shields, 1, "the Rock's shields")
    equals(_G.apInventory.systemCaps.shields, nil, "not the shared cap")
end)

test("shop per ship: a continued run sorts the shop again once its ship exists", function()
    local ship = sim.player
    sim.player = nil
    sim.startRun(false)
    sim.player = ship
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_ROCK"
    sim.starMap.worldLevel = 0
    local gifts = {}
    for slot = 1, 14 do
        gifts[#gifts + 1] = { location = "shop:" .. slot, slot = "Nina", item = "Item " .. slot, kind = "useful" }
    end
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {}, sectors = 7,
                      owners = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_ROCK" }, per = "per_class" })
    _G.apShopSlotCount = 14
    sim.player = nil
    apShopGiftsConfigure(gifts)
    sim.startRun(false)
    equals(shownItems(), "", "no ship yet: nothing can be sorted")
    sim.player = ship
    sim.tick(1)
    equals(shownItems(), "Item 8", "the Rock's package as soon as the ship is there")
    sim.player.myBlueprint.blueprintName = "PLAYER_SHIP_HARD"
end)

test("at a store, a weapon that would go to cargo waits for the jump, so the freed slot is kept for buying", function()
    sim.startRun(true)
    sim.slots.weapon = 1
    sim.equipped.weapon = { "BEAM_2" }
    sim.cargoCap = 4
    sim.cargo = { "BEAM_2", "BEAM_2", "BEAM_2" }
    sim.setStore(true)
    sim.clearLog()
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    sim.tick(240)
    equals(#sim.cargo, 3, "the free cargo slot stays free at the store")
    equals(#_G.apFillerPendingForTesting(), 1, "the weapon waits")
    equals(_G.apFillerWaitingItems()[1].reason, "store", "and the Journal says the slot is kept for the store, not that the hold is full")
    sim.equipped.weapon = {}
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.equipped.weapon, 1, "arriving at another store, a free weapon slot still takes it")
    apQueueItem({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam" })
    sim.jumpArrive()
    sim.tick(240)
    equals(#_G.apFillerPendingForTesting(), 1, "the next one waits again for want of a slot")
    sim.setStore(false)
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.cargo, 4, "after the jump, away from the store, it goes to cargo")
    equals(#_G.apFillerPendingForTesting(), 0, "nothing left waiting")
    sim.cargo = {}
    sim.cargoCap = 999
end)

test("an Archipelago beacon counts as a store too, though its store comes from a sub-event", function()
    sim.startRun(true)
    sim.slots.weapon = 0
    sim.cargoCap = 4
    sim.cargo = { "BEAM_2", "BEAM_2", "BEAM_2" }
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.event = { store = false, eventName = "AP_STORE_EVENT" }
    check(apAtAStore(), "the beacon is seen as a store")
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    sim.tick(240)
    equals(#sim.cargo, 3, "the free cargo slot stays free for buying a package")
    sim.starMap.currentLoc.event = { store = false, eventName = "HOSTILE_REBEL" }
    check(not apAtAStore(), "an ordinary beacon is not")
    sim.cargo = {}
    sim.cargoCap = 999
end)

test("at a store, the cargo hold still fills up, all but its last slot", function()
    sim.startRun(true)
    sim.slots.weapon = 0
    sim.cargoCap = 4
    sim.cargo = { "BEAM_2" }
    sim.setStore(true)
    for _ = 1, 3 do apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" }) end
    sim.tick(240)
    equals(#sim.cargo, 3, "two arrive in cargo, the last slot stays free")
    equals(#_G.apFillerPendingForTesting(), 1, "only the third waits")
    sim.cargo = {}
    sim.cargoCap = 999
end)

test("arriving at a store, a delivery made at the jump does not take the last cargo slot", function()
    sim.startRun(true)
    sim.slots.weapon = 0
    sim.cargoCap = 4
    sim.cargo = { "BEAM_2", "BEAM_2", "BEAM_2" }
    sim.setStore(false)
    sim.setStore(true)
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    sim.tick(240)
    equals(#sim.cargo, 3, "held at the store")
    -- The game still points at the beacon left behind during the jump: here, one without a store.
    sim.starMap.currentLoc.event = { store = false, eventName = "NOTHING" }
    sim.jumpArrive()
    sim.starMap.currentLoc.event = { store = true }
    equals(#sim.cargo, 3, "the delivery made at the jump waits for the new beacon to be known")
    sim.tick(240)
    equals(#sim.cargo, 3, "and the new beacon has a store: the last slot stays free")
    sim.cargo = {}
    sim.cargoCap = 999
end)

test("a weapon received in the middle of a stay waits for the next jump, and the player is told", function()
    sim.startRun(true)
    sim.tick(10)
    sim.slots.weapon = 4
    sim.equipped.weapon = {}
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    sim.tick(240)
    equals(#sim.equipped.weapon, 0, "not in the middle of the stay")
    sim.clearLog()
    sim.jumpArrive()
    sim.tick(2)
    equals(#sim.equipped.weapon, 1, "it comes aboard as the ship arrives")
    sim.slots.weapon = 0
    sim.cargo = { "BEAM_2", "BEAM_2", "BEAM_2", "BEAM_2" }
    for _ = 1, 3 do apQueueItem({ kind = "weapon", bp = "BEAM_2", display = "Halberd Beam" }) end
    sim.clearLog()
    sim.jumpArrive()
    sim.tick(4)
    check(sim.shown(apT("item.waiting.many", { n = 3 })),
        "what does not fit: the player reads once that it waits, with the Journal's count")
    equals(#_G.apFillerWaitingItems(), 3, "and the Journal lists the three copies")
    sim.cargo = {}
end)

test("arriving in a fight, weapons come aboard once it is over, at the same beacon", function()
    sim.startRun(true)
    sim.tick(10)
    sim.slots.weapon = 4
    sim.equipped.weapon = {}
    apQueueItem({ kind = "weapon", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    sim.enemy = sim.makeShip(1)
    sim.jumpArrive()
    sim.tick(240)
    equals(#sim.equipped.weapon, 0, "not during the fight")
    sim.enemy = nil
    sim.tick(2)
    equals(#sim.equipped.weapon, 1, "right after it, without waiting for another jump")
end)

test("items held during a fight come in one line naming them once it is over", function()
    sim.startRun(true)
    sim.tick(10)
    apNotifyResetForTesting()
    sim.enemy = sim.makeShip(1)
    sim.jumpArrive()
    sim.tick(10)
    local names = { "Drone Parts", "Hull Repair", "30 Scrap", "Fuel", "Missiles", "10 Scrap" }
    local res = { "drone_parts", "hull", "scrap", "fuel", "missiles", "scrap" }
    for index, name in ipairs(names) do
        apQueueItem({ kind = "filler", res = res[index], n = 1, display = name, sender = "Nina" })
    end
    sim.tick(240)
    sim.clearLog()
    sim.enemy = nil
    sim.tick(240)
    check(sim.shown(apT("item.received.list.more", { items = "Drone Parts, Hull Repair, 30 Scrap, Fuel, Missiles",
                                                   n = 1 })), "one line names what came")
    local lines = 0
    for _, line in ipairs(sim.screen) do if line:find("Drone Parts", 1, true) then lines = lines + 1 end end
    equals(lines, 1, "and only one")
end)

test("a bundle opening several items in stores says it in one line, and the Journal says they wait for the fight", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopForgetSeed()
    apShopConfigure({ mode = "rarity_boost", deliver = true, baseline = {} })
    sim.startRun(true)
    sim.tick(10)
    apNotifyResetForTesting()
    sim.enemy = sim.makeShip(1)
    sim.jumpArrive()
    sim.tick(10)
    sim.clearLog()
    apApplyShopItem({ kind = "shop", bp = "LASER_BURST_3", display = "Burst Laser Mark III" })
    apApplyShopItem({ kind = "shop", bp = "MISSILES_2", display = "Artemis Missiles" })
    apApplyShopItem({ kind = "shop", bp = "DEFENSE_1", display = "Defense Drone Mark I" })
    sim.tick(2)
    local names = table.concat({ apBlueprintLabel("LASER_BURST_3", "Burst Laser Mark III"),
        apBlueprintLabel("MISSILES_2", "Artemis Missiles"), apBlueprintLabel("DEFENSE_1", "Defense Drone Mark I") }, ", ")
    check(sim.shown(apT("shop.unlocked.list", { items = names })), "one line names the three")
    check(not shownKey("shop.unlocked", { item = "Artemis Missiles" }), "not a line each")
    local waiting = _G.apFillerWaitingItems()
    equals(#waiting, 3, "the three copies wait")
    equals(waiting[1] and waiting[1].reason, "fight", "for the end of the fight, as the Journal says")
    sim.enemy = nil
    sim.tick(240)
end)

test("TrapLink: a trap received long ago no longer counts as a partner on the link", function()
    _G.apTrapLink.enabled = true
    apTrapLinkReceive("Other", "Ice Trap")
    check(apTrapLinkPartnerSeen(), "a trap just came in: someone is there")
    apTrapLinkAgePartner(300)
    check(apTrapLinkPartnerSeen(), "still there five minutes later")
    apTrapLinkAgePartner(301)
    check(not apTrapLinkPartnerSeen(), "ten minutes without a trap: no partner assumed")
    apTrapLinkReceive("Other", "Ice Trap")
    apTrapLinkForgetPartner()
    check(not apTrapLinkPartnerSeen(), "and a disconnect forgets the partner too")
    _G.apTrapLink.enabled = false
end)
