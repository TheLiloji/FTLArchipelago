local TAG = "[AP-check] "

local function checkLog(message)
    log(TAG .. message)
end

local lastSector = nil

local unsent = {}

local SENT, PENDING, NO_LOCATION = "sent", "pending", "no_location"

-- Checks the server has not taken yet are kept in the profile, per seed and slot, so closing FTL before the
-- server comes back does not lose them: they go out at the next connection. Solo mode keeps its own progress.
local unsentLoadedFor = nil
local unsentSaved = false
local function unsentKey()
    local contract = _G.apContractState
    if _G.apSoloEnabled or contract == nil or contract.connected ~= true or _G.apNetRememberText == nil then
        return nil
    end
    local base = "ap_unsent_" .. tostring(_G.apSeedFingerprint and apSeedFingerprint() or 0)
    return _G.apNetSlotKey and apNetSlotKey(base) or base
end

local sent = {}

local function restoreUnsent()
    local key = unsentKey()
    if key == nil or unsentLoadedFor == key then
        return key
    end
    unsentLoadedFor = key
    local text = _G.apNetRecallText and apNetRecallText(key) or ""
    unsentSaved = text ~= ""
    local queued = {}
    for _, id in ipairs(unsent) do queued[id] = true end
    local restored = 0
    for id in text:gmatch("[^|]+") do
        if not queued[id] then
            queued[id] = true
            unsent[#unsent + 1] = id
            sent[id] = true
            restored = restored + 1
        end
    end
    if restored > 0 then
        checkLog(restored .. " check(s) kept from an earlier session, waiting for the server")
    end
    return key
end

local function saveUnsent()
    local key = restoreUnsent()
    if key == nil then
        return
    end
    -- Nothing waiting is the usual case: write only when there is something, or when it just emptied.
    if #unsent == 0 and not unsentSaved then
        return
    end
    local list = {}
    for _, id in ipairs(unsent) do list[#list + 1] = tostring(id) end
    apNetRememberText(key, table.concat(list, "|"))
    unsentSaved = #list > 0
end

local function pushToServer(id)
    if _G.apNetSendCheck == nil or _G.apLocationNameFor == nil then
        return PENDING
    end
    local name = _G.apLocationNameFor(id)
    if name == nil then
        if _G.apSeedKnowsLocations and _G.apSeedKnowsLocations() then
            return NO_LOCATION
        end
        return PENDING
    end
    local ok, accepted = pcall(_G.apNetSendCheck, name)
    if ok and accepted ~= false then
        return SENT
    end
    return PENDING
end

function apResendPendingChecks()
    restoreUnsent()
    if #unsent == 0 then
        return 0
    end
    local still = {}
    local sentCount = 0
    for _, id in ipairs(unsent) do
        local issue = pushToServer(id)
        if issue == SENT then
            sentCount = sentCount + 1
        elseif issue == PENDING then
            still[#still + 1] = id
        end
    end
    unsent = still
    saveUnsent()
    if sentCount > 0 then
        checkLog(sentCount .. " pending check(s) resent, " .. #unsent .. " remaining")
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("check.resent", { n = sentCount }))
        end
    end
    return sentCount
end

function apPendingCheckCount()
    return #unsent
end

local tutorialWarned = false
local outOfSeed = {}

-- A run only counts for a seed that was loaded when it started, and still is: a run played without one
-- has none of the seed's limits. The seed is written in the run's own save, so Continue cannot bring
-- back a run from another seed.
local runSeed = nil
local runFromSave = false
local seedlessWarned = false

local function seedLoaded()
    local contract = _G.apContractState
    return contract ~= nil and contract.connected == true
end

local function currentSeed()
    return seedLoaded() and (_G.apSeedFingerprint and apSeedFingerprint() or 0) or nil
end

local function savedRunSeed()
    local ok, value = pcall(function() return Hyperspace.playerVariables.ap_run_seed end)
    if ok and type(value) == "number" and value ~= 0 then
        return value
    end
    return nil
end

local function saveRunSeed(seed)
    pcall(function() Hyperspace.playerVariables.ap_run_seed = seed or 0 end)
end

local function seedMatches()
    if runFromSave then
        runSeed = savedRunSeed()
    end
    local seed = currentSeed()
    local started = runSeed == seed or (_G.apRunStartCheckForTesting == false and seed ~= nil)
    return seed ~= nil and started
end

local function currentLayout()
    local ok, name = pcall(function()
        return Hyperspace.ships.player.myBlueprint.blueprintName
    end)
    if ok and name and name ~= "" then
        return name
    end
    return nil
end

-- The run's ship must have come from Archipelago too: FTL unlocks ships by itself and cannot lock them
-- again. A refusal is written in the run's save, so it holds after a restart or once the key comes in.
-- Until the inventory is complete nothing is decided, and checks made meanwhile are held, not lost.
local SHIP_REFUSALS = { [1] = "not_received", [2] = "not_in_seed" }
local SHIP_CODES = { not_received = 1, not_in_seed = 2 }
local SHIP_MESSAGES = { not_received = "check.run_ship_not_received", not_in_seed = "check.run_ship_not_in_seed" }
local shipRefusal = nil
-- The layout already judged fine in this run: a key or a layout received later (waiting in the queue a moment)
-- must not make it "unknown" again, or a purchase made meanwhile would be refused.
local shipAccepted = nil
local shipWarned = false
local held, heldIds, heldVictory = {}, {}, nil

local function savedShipRefusal()
    local ok, value = pcall(function() return Hyperspace.playerVariables.ap_run_ship_refused end)
    return ok and SHIP_REFUSALS[value] or nil
end

local function saveShipRefusal(code)
    pcall(function() Hyperspace.playerVariables.ap_run_ship_refused = code end)
end

-- The hangar keeps bStartedGame on and shows each ship browsed as the player's: only a run is judged.
local function inRun()
    local ok, running = pcall(function()
        local app = Hyperspace.App
        return app.world.bStartedGame == true and app.menu.bOpen ~= true and app.menu.shipBuilder.bOpen ~= true
    end)
    return ok and running == true
end

local function shipStatus()
    if _G.apShipCheckForTesting == false then
        return "ok"
    end
    if not inRun() then
        return "unknown"
    end
    shipRefusal = shipRefusal or savedShipRefusal()
    if shipRefusal ~= nil then
        return shipRefusal
    end
    if shipAccepted ~= nil and shipAccepted == currentLayout() then
        return "ok"
    end
    if not (_G.apInventorySynced and apInventorySynced()) then
        return "unknown"
    end
    local layout = currentLayout()
    if layout == nil then
        return "unknown"
    end
    local status = _G.apShipReceived and apShipReceived(layout) or "ok"
    if status == "ok" then
        shipAccepted = layout
    end
    if SHIP_CODES[status] then
        shipRefusal = status
        saveShipRefusal(SHIP_CODES[status])
        checkLog("this run's ship (" .. layout .. ") is " .. status .. ": nothing it does counts")
    end
    return status
end

-- nil when the run counts, else "seed", "unknown" (not decided yet), "not_received" or "not_in_seed".
local function runRefusal()
    if not seedMatches() then
        return "seed"
    end
    local status = shipStatus()
    if status == "ok" then
        return nil
    end
    return status
end

function apRunRefusal()
    return runRefusal()
end

-- For items: a run not decided yet keeps them as before, it is only refused once its ship is known.
function apRunMatchesSeed()
    local refusal = runRefusal()
    return refusal == nil or refusal == "unknown"
end

local function warnShip(refusal)
    if shipWarned then
        return
    end
    shipWarned = true
    local layout = currentLayout()
    local ship = layout and ((_G.apShipLabel and _G.apShipLabel(layout)) or layout) or "?"
    if _G.apNotifyWarning then
        _G.apNotifyWarning(apT(SHIP_MESSAGES[refusal], { ship = ship }))
    end
end

-- A run started with a seed and continued offline (FTL restarted, not connected yet): nothing proves it is
-- another seed's run, so what it does waits for the connection instead of being thrown away.
local offlineHeldWarned = false

local function offlineSeededRun()
    if currentSeed() ~= nil then
        return false
    end
    if runFromSave then
        runSeed = savedRunSeed()
    end
    return runSeed ~= nil and runSeed ~= 0
end

function apRunCounts()
    if currentSeed() ~= nil then
        offlineHeldWarned = false
    end
    local refusal = runRefusal()
    if refusal == nil then
        return true
    end
    if refusal == "seed" and offlineSeededRun() then
        if not offlineHeldWarned then
            offlineHeldWarned = true
            checkLog("offline run of a seed: its checks wait for the connection")
            if _G.apNotifyWarning then
                _G.apNotifyWarning(apT("check.offline_held"))
            end
        end
        return false, "unknown"
    end
    if refusal == "seed" then
        if not seedlessWarned then
            seedlessWarned = true
            checkLog("this run was not started with the current seed loaded: nothing it does counts")
            if _G.apNotifyWarning then
                _G.apNotifyWarning(apT("check.run_without_seed"))
            end
        end
    elseif refusal ~= "unknown" then
        warnShip(refusal)
    end
    return false, refusal
end

-- A shop package stays on sale instead: holding it would sell it twice.
local function hold(id, label)
    if heldIds[id] or tostring(id):sub(1, 5) == "shop:" then
        return
    end
    if _G.apLocationNameFor and apLocationNameFor(id) == nil
        and _G.apSeedKnowsLocations and apSeedKnowsLocations() then
        return
    end
    heldIds[id] = true
    held[#held + 1] = { id = id, label = label }
    checkLog("held until the inventory is complete: " .. tostring(id))
end

local function releaseHeld()
    if #held == 0 and heldVictory == nil then
        return
    end
    if runRefusal() == "unknown" or offlineSeededRun() then
        return
    end
    local waiting, victory = held, heldVictory
    held, heldIds, heldVictory = {}, {}, nil
    checkLog(#waiting .. " held check(s) decided now that the inventory is complete")
    for _, entry in ipairs(waiting) do
        apSendCheck(entry.id, entry.label)
    end
    if victory then
        apVictoryWith(victory)
    end
end

function apHeldCheckCount()
    return #held + (heldVictory and 1 or 0)
end

function apSendCheck(id, label)
    if sent[id] then
        return false
    end

    local counts, refusal = apRunCounts()
    if not counts then
        if refusal == "unknown" then
            hold(id, label)
        end
        return false
    end

    if _G.apTutorialRunning and _G.apTutorialRunning() then
        if not tutorialWarned then
            tutorialWarned = true
            checkLog("tutorial in progress: no check is sent to the server")
        end
        return false
    end

    local name = _G.apLocationNameFor and _G.apLocationNameFor(id) or nil
    local onServer = (_G.apNetConnected and _G.apNetConnected()) or _G.apSoloEnabled
    if name == nil and onServer and _G.apSeedKnowsLocations and _G.apSeedKnowsLocations() then
        if not outOfSeed[id] then
            outOfSeed[id] = true
            checkLog("out of seed, nothing announced or sent: " .. tostring(id))
        end
        return false
    end

    sent[id] = true
    checkLog("CHECK " .. id .. (label and ("  (" .. label .. ")") or ""))

    local held = pushToServer(id) == PENDING
    if held then
        restoreUnsent()
        unsent[#unsent + 1] = id
        saveUnsent()
    end

    if _G.apNotifyCheck then
        -- A shop package already says where it goes.
        local found = tostring(id):sub(1, 5) ~= "shop:" and _G.apNetScoutedItem and apNetScoutedItem(id) or nil
        _G.apNotifyCheck(name or label or id, found, held)
    end
    return true
end

function apCheckAlreadySent(id)
    return sent[id] == true
end

-- Only this slot's own locations count, each once: a key done offline that the seed does not have, or two keys
-- for the same location, would push the share past 100 %.
function apCheckCount()
    local names = (_G.apContractState and _G.apContractState.locNames) or {}
    local total = 0
    for _ in pairs(names) do
        total = total + 1
    end

    local done = {}
    local sentCount = 0
    for key in pairs(sent) do
        local name = names[key]
        if name ~= nil and not done[name] then
            done[name] = true
            sentCount = sentCount + 1
        end
    end

    return { sent = math.min(sentCount, total), total = total }
end

function apAdoptCheckedLocations(names)
    if type(names) ~= "table" then
        return 0
    end
    restoreUnsent()
    local adopted = 0
    for _, name in ipairs(names) do
        local key = _G.apCheckKeyFor and _G.apCheckKeyFor(name) or nil
        if key ~= nil and _G.apLocationNameFor and _G.apLocationNameFor(key) ~= nil
            and not sent[key] then
            sent[key] = true
            adopted = adopted + 1
        end
    end

    local still = {}
    for _, id in ipairs(unsent) do
        local known = false
        for _, name in ipairs(names) do
            if _G.apLocationNameFor and _G.apLocationNameFor(id) == name then
                known = true
                break
            end
        end
        if not known then still[#still + 1] = id end
    end
    local already = #unsent - #still
    unsent = still
    saveUnsent()
    if already > 0 then
        checkLog(already .. " pending check(s) the server already knew about: not resent")
    end

    if adopted > 0 then
        checkLog(adopted .. " check(s) recovered from the server")
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("check.adopted", { n = adopted }))
        end
    end
    return adopted
end

function apForgetChecks()
    sent = {}
    unsent = {}
    unsentLoadedFor, unsentSaved = nil, false
    outOfSeed = {}
end

function apRestoreSentChecks(keys)
    for _, key in ipairs(keys) do
        sent[key] = true
    end
end

function apForgetChecksForTesting()
    sent = {}
    unsent = {}
    unsentLoadedFor, unsentSaved = nil, false
    tutorialWarned = false
    outOfSeed = {}
    checkLog("checks forgotten (tests)")
end

local function progressionShip(layout)
    local goal = _G.apGoal and apGoal()
    if goal and goal.by_ship then
        return (layout:gsub("_[23]$", ""))
    end
    return layout
end

local function progressionKey(layout, suffix)
    local goal = _G.apGoal and apGoal()
    return (goal and goal.by_ship and "cruiser:" or "") .. progressionShip(layout) .. suffix
end

local function achievementAllowed(achievement, layout)
    local goal = _G.apGoal and apGoal()
    local required = goal and (goal.achievement_layouts or {})[achievement]
    return required == nil or required == layout
end

local function watchedAchievements(layout)
    local data = _G.apGameData
    if data == nil then
        return {}
    end

    local watched = {}
    for _, ach in ipairs(data.generalAchievements) do
        watched[#watched + 1] = ach
    end

    local base = layout and layout:gsub("_[23]$", "") or nil
    if base and data.shipAchievements[base] then
        for _, ach in ipairs(data.shipAchievements[base]) do
            watched[#watched + 1] = ach
        end
    end

    -- Achievements the base game does not have (Multiverse's) belong to no ship: always watched.
    local known = {}
    for _, ach in ipairs(data.generalAchievements) do known[ach] = true end
    for _, list in pairs(data.shipAchievements) do
        for _, ach in ipairs(list) do known[ach] = true end
    end
    for _, ach in ipairs(_G.apSeedAchievements and apSeedAchievements() or {}) do
        if not known[ach] then
            watched[#watched + 1] = ach
        end
    end
    return watched
end

-- FTL keeps its own achievements apart: Hyperspace's tracker only holds the ones mods add (Multiverse's).
-- Both are read; an older module that cannot read FTL's leaves only the second, and says so once.
local achievementModuleWarned = false

local function achievementStatus(tracker, ach)
    local status = -1
    local vanilla = _G.apNetAchievementStatus and apNetAchievementStatus(ach) or nil
    if vanilla ~= nil then
        status = vanilla
    elseif not achievementModuleWarned then
        achievementModuleWarned = true
        checkLog("this Hyperspace build cannot read FTL's achievements: only custom ones are seen")
    end
    local ok, custom = pcall(function() return tracker:GetAchievementStatus(ach) end)
    if ok and type(custom) == "number" and custom > status then
        status = custom
    end
    return status
end

-- Sweet Revenge: Hyperspace's own test for it asks for a hull above 0 and below 1, which never happens, so FTL
-- never gives it. The kill is seen here instead: a crystal shard takes the enemy's hull from above 0 to 0.
local CRYSTAL_ACH = "ACH_CRYSTAL_SHARD"
local crystalKill = false

function apCrystalShardHit(shipManager, damage)
    if shipManager == nil or damage == nil or shipManager.iShipId ~= 1 or damage.crystalShard ~= true then
        return
    end
    local hull = shipManager.ship.hullIntegrity.first
    if hull > 0 or hull + (shipManager.iLastDamage or 0) <= 0 then
        return
    end
    crystalKill = true
    checkLog("enemy ship killed by a crystal shard: " .. CRYSTAL_ACH)
    if _G.apNetUnlockAchievement then
        pcall(apNetUnlockAchievement, CRYSTAL_ACH)
    end
end

script.on_internal_event(Defines.InternalEvents.DAMAGE_AREA_HIT, function(shipManager, _, _, damage)
    apTry(TAG, function() apCrystalShardHit(shipManager, damage) end)
    return Defines.Chain.CONTINUE
end)

local function pollAchievements(layout)
    local tracker = Hyperspace.CustomAchievementTracker.instance
    for _, ach in ipairs(watchedAchievements(layout)) do
        local status = achievementStatus(tracker, ach)
        if ach == CRYSTAL_ACH and crystalKill then
            status = math.max(status, 0)
        end
        if status >= 0 and achievementAllowed(ach, layout) then
            apSendCheck("ach:" .. ach,
                apT("check.label.achievement", { name = apAchievementLabel(ach) }))
        end
    end
    crystalKill = false
end

local function pollSystems(layout)
    local player = Hyperspace.ships.player
    if player == nil then
        return
    end
    local ship = layout and layout:gsub("_[23]$", "") or nil
    local systems = player.vSystemList
    for index = 0, systems:size() - 1 do
        local system = systems[index]
        local name = Hyperspace.ShipSystem.SystemIdToName(system.iSystemType)
        if name ~= nil and name ~= "" then
            local label = (_G.apSystemLabel and _G.apSystemLabel(name)) or name
            apSendCheck("sys:" .. name, apT("check.label.system", { name = label }))
            local perShip = ship and (ship .. ":sys:" .. name) or nil
            if perShip and _G.apLocationNameFor and apLocationNameFor(perShip) ~= nil then
                apSendCheck(perShip, apT("check.label.system", { name = label }))
            end
            local level = system.powerState and system.powerState.second or 1
            for tier = 2, level do
                apSendCheck("sys:" .. name .. ":" .. tier,
                    apT("check.label.system.level", { name = label, n = tier }))
            end
        end
    end
end

-- The crew aboard when the run started, one by one: a human who joins the Kestrel's human crew is still a
-- recruit, so the check goes by who joined, not by which species was already there.
local startingCrew = nil

local function crewKey(member)
    local ok, id = pcall(function() return member.extend.selfId end)
    if ok and id ~= nil and id >= 0 then
        return "id" .. tostring(id)
    end
    return "name:" .. tostring(member.name) .. ":" .. tostring(member.species)
end

-- Multiverse splits species into kinds (engi_separatist, human_soldier, zoltan_monk...): each counts as its race.
local RACE_FAMILY = {
    human = "human", engi = "engi", energy = "energy", zoltan = "energy", mantis = "mantis",
    rock = "rock", slug = "slug", anaerobic = "anaerobic", lanius = "anaerobic", crystal = "crystal",
    -- Multiverse's own races, each with its variants (orchid_vampweed, phantom_goul...).
    orchid = "orchid", shell = "shell", leech = "leech", phantom = "phantom", spider = "spider",
    lizard = "lizard", cognitive = "cognitive", siren = "siren", pony = "pony", obelisk = "obelisk",
}

function apRaceFamily(species)
    species = tostring(species or "")
    return RACE_FAMILY[species] or RACE_FAMILY[species:match("^(%a+)_") or ""] or species
end

-- A Multiverse unique crew member (unique_turzil...) has its own species but draws on its race's sprites:
-- it counts as that race. Multiverse's own races stay themselves.
local function raceSpecies(member, species)
    if not species:match("^unique_") then
        return species
    end
    local ok, base = pcall(function() return member.extend:GetDefinition().animBase end)
    if ok and base ~= nil and RACE_FAMILY[apRaceFamily(base)] ~= nil then
        return tostring(base)
    end
    return species
end

-- Our living crew, not counting drones or boarders: who -> species, and who -> the game's own species.
local function crewAboard()
    local crew, raw = {}, {}
    local player = Hyperspace.ships.player
    if player == nil then
        return nil
    end
    local list = player.vCrewList
    for index = 0, list:size() - 1 do
        local member = list[index]
        local drone = false
        if member.IsDrone ~= nil then
            local ok, result = pcall(function() return member:IsDrone() end)
            drone = ok and result == true
        end
        if member.iShipId == 0 and not member.bDead and not drone then
            local species = tostring(member.species or "")
            if species ~= "" then
                crew[crewKey(member)] = raceSpecies(member, species)
                raw[crewKey(member)] = { species = species, name = tostring(member:GetName()) }
            end
        end
    end
    return crew, raw
end

-- Eto's idea, after Outer Wilds: each Multiverse character met on the way (a unique crew member) knows where one
-- thing is. One free hint per character and per seed, so a new run does not bring it again.
local function characterJoined(member)
    local key = "ap_character_" .. tostring(_G.apSeedFingerprint and apSeedFingerprint() or 0) .. "_" .. member.species
    if not _G.apNetRecall or apNetRecall(key) > 0 then
        return
    end
    apNetRemember(key, 1)
    local given = _G.apHintPurchase and apHintPurchase()
    checkLog(member.species .. " joined: " .. (given and "free hint asked" or "no hint left to give"))
    if given and _G.apNotifyStatus then
        _G.apNotifyStatus(apT("crew.character.hint", { name = member.name }))
    end
end

local function pollCrew()
    local present, raw = crewAboard()
    if present == nil then
        return
    end
    if startingCrew == nil then
        startingCrew = present
        return
    end
    for key, species in pairs(present) do
        if startingCrew[key] == nil then
            local race = apRaceFamily(species)
            local label = (_G.apRaceLabel and _G.apRaceLabel(race)) or race
            apSendCheck("crew:" .. race, apT("check.label.crew", { name = label }))
            if raw[key].species:match("^unique_") then
                characterJoined(raw[key])
                -- multiverse_characters: each character's own check, a variant counting for its character.
                local base = (_G.apMvCharacterOf or {})[raw[key].species] or raw[key].species
                local check = "char:" .. base
                if _G.apLocationNameFor and apLocationNameFor(check) ~= nil then
                    apSendCheck(check, apT("check.label.character", { name = raw[key].name }))
                end
            end
        end
    end
end

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    if startingCrew == nil then
        pcall(function()
            startingCrew = crewAboard()
        end)
    end
    apTry(TAG, function()
        releaseHeld()
        -- Said as the run starts, not at its first check: the player can still go back to the hangar.
        if not shipWarned and seedMatches() then
            local status = shipStatus()
            if SHIP_CODES[status] then
                warnShip(status)
            end
        end
    end)
end)

-- beacon_checks: the beacons explored across every run of the seed send "Explore 25 Beacons", 50, 75... The count
-- is kept in the profile, per seed and slot; only a run that counts adds to it.
local BEACON_STEP = 25
local MAX_BEACON_CHECKS = 10

local function beaconKey()
    local fingerprint = _G.apSeedFingerprint and apSeedFingerprint() or 0
    local base = "ap_beacons_" .. tostring(fingerprint)
    return _G.apNetSlotKey and apNetSlotKey(base) or base
end

function apBeaconsExplored()
    return math.floor(tonumber(_G.apNetRecall and apNetRecall(beaconKey()) or 0) or 0)
end

local function beaconChecksOn()
    return _G.apLocationNameFor ~= nil and apLocationNameFor("beacons:" .. BEACON_STEP) ~= nil
end

function apCountBeacon()
    if not beaconChecksOn() or not apRunCounts() then
        return 0
    end
    local total = apBeaconsExplored() + 1
    if _G.apNetRemember then apNetRemember(beaconKey(), total) end
    local sentNow = 0
    for n = 1, MAX_BEACON_CHECKS do
        local count = n * BEACON_STEP
        local key = "beacons:" .. count
        if total >= count and apLocationNameFor(key) ~= nil and not apCheckAlreadySent(key) then
            if apSendCheck(key, apT("check.label.beacons", { n = count })) then
                sentNow = sentNow + 1
            end
        end
    end
    return sentNow
end

-- blue_choice_checks: a blue choice picked in an event sends "Blue Choice 1", 2, 3... The count goes across every run
-- of the seed, in the profile per seed and slot like the beacons, and one per beacon at most: a menu with a blue
-- choice, opened again and again, gives no more. FTL marks a choice its requirement makes blue with type 2.
local BLUE_TYPE = 2
local MAX_BLUE_CHOICE_CHECKS = 10
local blueBox = nil
local blueCountedHere = false

local function blueKey()
    local fingerprint = _G.apSeedFingerprint and apSeedFingerprint() or 0
    local base = "ap_blue_" .. tostring(fingerprint)
    return _G.apNetSlotKey and apNetSlotKey(base) or base
end

function apBlueChoicesPicked()
    return math.floor(tonumber(_G.apNetRecall and apNetRecall(blueKey()) or 0) or 0)
end

local function blueChecksOn()
    return _G.apLocationNameFor ~= nil and apLocationNameFor("blue:1") ~= nil
end

function apCountBlueChoice()
    if blueCountedHere or not blueChecksOn() or not apRunCounts() then
        return 0
    end
    blueCountedHere = true
    local total = apBlueChoicesPicked() + 1
    if _G.apNetRemember then apNetRemember(blueKey(), total) end
    local sentNow = 0
    for n = 1, math.min(total, MAX_BLUE_CHOICE_CHECKS) do
        local key = "blue:" .. n
        if apLocationNameFor(key) ~= nil and not apCheckAlreadySent(key) then
            if apSendCheck(key, apT("check.label.blue_choice", { n = n })) then
                sentNow = sentNow + 1
            end
        end
    end
    return sentNow
end

-- The box that was open: was the choice taken one of its blue ones? Read before the next box replaces it, or once
-- it closes. FTL leaves selectedChoice at -1 by then: the choice is the one under the mouse (potentialChoice), the one
-- last hovered, or the number key just pressed (1 to 9 pick a choice too, with nothing hovered).
local function hoveredChoice()
    local ok, hover = pcall(function() return Hyperspace.App.gui.choiceBox.potentialChoice end)
    hover = ok and tonumber(hover) or nil
    if hover ~= nil and hover >= 0 then
        return math.floor(hover)
    end
    return nil
end

local function readBluePick()
    local box = blueBox
    blueBox = nil
    if box == nil then
        return
    end
    local picked = box.key
    if picked == nil then
        picked = hoveredChoice() or box.hover
    end
    if picked ~= nil and box.blue[picked] then
        checkLog("blue choice " .. picked .. " picked in " .. box.event)
        apCountBlueChoice()
    end
end

-- Menus the player opens again and again, not events met at a beacon: Multiverse's sector map (ATLAS_MENU, its
-- scanner and buoys in blue), its ship menu (STORAGE_CHECK), reroutes, tasks, hotkeys and start menus. A blue choice
-- there would be a free check at every beacon. Their submenus are unnamed events: they go with the menu they open from.
local MENU_PREFIXES = {
    "ATLAS_", "LOAD_ATLAS", "CURA_LOAD_ATLAS", "CLOBBER_ATLAS", "REROUTE_MENU", "STORAGE_CHECK", "SPAWN_STORAGE",
    "COMBAT_CHECK_", "CURA_TASK", "START_BEACON", "START_BOON", "START_DIFFICULT", "DETECTIVE_EVIDENCE_MENU",
    "REMOTE_COLONY_MENU", "MONK_EYE_OPTIONS",
}
local inMenu = false

local function isMenu(name)
    for _, prefix in ipairs(MENU_PREFIXES) do
        if name:sub(1, #prefix) == prefix then return true end
    end
    return false
end

local function noteBlueChoices(choiceBox, event)
    local name = event ~= nil and tostring(event.eventName or "") or ""
    if name ~= "" then
        inMenu = isMenu(name)
    end
    if not blueChecksOn() or name:sub(1, 3) == "AP_" or inMenu then
        return
    end
    if name == "" then
        name = "?"
    end
    local blue = {}
    local found = false
    local choices = choiceBox.choices
    for i = 0, choices:size() - 1 do
        if math.floor(tonumber(choices[i].type) or 0) == BLUE_TYPE then
            blue[i] = true
            found = true
        end
    end
    if found then
        blueBox = { blue = blue, event = name }
        checkLog("blue choice offered in " .. name)
    end
end

function apBlueChoiceResetForTesting()
    blueBox = nil
    inMenu = false
    blueCountedHere = false
end

script.on_internal_event(Defines.InternalEvents.PRE_CREATE_CHOICEBOX, function()
    apTry(TAG, readBluePick)
end)

script.on_internal_event(Defines.InternalEvents.POST_CREATE_CHOICEBOX, function(choiceBox, event)
    apTry(TAG, noteBlueChoices, choiceBox, event)
end)

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    if blueBox == nil then
        return
    end
    local ok, open = pcall(function() return Hyperspace.App.gui.choiceBoxOpen end)
    if ok and not open then
        -- After a real jump the event's box is made during the arrival, and FTL only shows it some frames later:
        -- not shown yet is not closed.
        if blueBox.shown then
            apTry(TAG, readBluePick)
        end
        return
    end
    blueBox.shown = true
    -- A key press is only good for the frame it happened in: the box it picked from is read in that same frame.
    blueBox.key = nil
    blueBox.hover = hoveredChoice() or blueBox.hover
end)

-- Every box closed: the next unnamed one is not part of a menu.
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    if not inMenu then
        return
    end
    local ok, open = pcall(function() return Hyperspace.App.gui.choiceBoxOpen end)
    if ok and not open then
        inMenu = false
    end
end)

-- The choice a number key picks. The key code follows the keyboard layout: on AZERTY the top row, without Shift,
-- gives the codes of the ampersand, é, the double quote, the apostrophe, (, -, è, _ and ç, and FTL picks a choice
-- with those too.
local AZERTY_CHOICE = { [38] = 0, [233] = 1, [34] = 2, [39] = 3, [40] = 4, [45] = 5, [232] = 6, [95] = 7, [231] = 8 }
local function choiceOfKey(n)
    if n == nil then return nil end
    n = math.floor(n)
    if n >= 49 and n <= 57 then return n - 49 end
    return AZERTY_CHOICE[n]
end

script.on_internal_event(Defines.InternalEvents.ON_KEY_DOWN, function(key)
    local choice = choiceOfKey(tonumber(key))
    if blueBox ~= nil and choice ~= nil then
        blueBox.key = choice
    end
end)

-- Not at the beacon a run starts at: Multiverse offers a blue choice there in every run (its database).
script.on_init(function(newGame)
    blueBox = nil
    blueCountedHere = newGame == true
end)

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager.iShipId ~= 0 then
        return
    end

    blueBox = nil
    blueCountedHere = false
    apTry(TAG, apCountBeacon)
    apTry(TAG, function()
        local layout = currentLayout()
        local starMap = Hyperspace.App.world.starMap
        local sector = math.floor(starMap.worldLevel) + 1

        if layout and sector ~= lastSector then
            lastSector = sector
            apSendCheck(progressionKey(layout, ":sector:" .. sector),
                apT("check.label.sector",
                    { n = sector, ship = apShipLabel(progressionShip(layout)) }))
        end

        pollAchievements(layout)
        pollSystems(layout)
        pollCrew()
    end)
end)

local previousOnRunEnd = apOnRunEnd

-- Victory Collects the Layout set to everything: the ship's own achievements, per-ship system checks and
-- fight checks.
local function collectShipChecks(layout)
    local ship = tostring(layout):gsub("_[23]$", "")
    local data = _G.apGameData or {}
    for _, achievement in ipairs((data.shipAchievements or {})[ship] or {}) do
        local key = "ach:" .. achievement
        if achievementAllowed(achievement, layout) and _G.apLocationNameFor and apLocationNameFor(key) ~= nil then
            apSendCheck(key, apT("check.label.achievement", {
                name = (_G.apAchievementLabel and apAchievementLabel(achievement)) or achievement }))
        end
    end
    for _, kind in ipairs({ ":sys:", ":fight:" }) do
        local prefix = ship .. kind
        for key, name in pairs(((_G.apContractState or {}).locNames) or {}) do
            if tostring(key):sub(1, #prefix) == prefix then
                apSendCheck(key, tostring(name))
            end
        end
    end
end

function apOnRunEnd(cause, detail)
    if previousOnRunEnd then
        previousOnRunEnd(cause, detail)
    end
    if cause ~= "victory" then
        return
    end
    apTry(TAG, function()
        local layout = currentLayout()
        local collect = tonumber(apSeedOption("victory_collects_layout") or 0) or 0
        if layout and collect >= 1 then
            local ship = apShipLabel(progressionShip(layout))
            for sector = 1, 8 do
                local key = progressionKey(layout, ":sector:" .. sector)
                if _G.apLocationNameFor and apLocationNameFor(key) ~= nil then
                    apSendCheck(key, apT("check.label.sector", { n = sector, ship = ship }))
                end
            end
        end
        if layout and collect >= 2 then
            collectShipChecks(layout)
        end
        if layout then
            apSendCheck(progressionKey(layout, ":victory"),
                apT("check.label.victory",
                    { ship = apShipLabel(progressionShip(layout)) }))
            apVictoryWith(layout)
        else
            checkLog("victory detected but unknown ship")
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("check.victory.unknown_ship"))
            end
        end
    end)
end

-- Hyperspace loads the run's variables after on_init, so a continued run reads its seed later.
script.on_init(function(newGame)
    lastSector = nil
    startingCrew = nil
    seedlessWarned = false
    offlineHeldWarned = false
    shipRefusal = nil
    shipAccepted = nil
    shipWarned = false
    held, heldIds, heldVictory = {}, {}, nil
    runFromSave = newGame == false
    if runFromSave then
        runSeed = nil
    else
        runSeed = currentSeed()
        saveRunSeed(runSeed)
        saveShipRefusal(0)
    end
end)

-- Solo started during a run that had no seed: the run takes this one.
function apRunAdoptSeed()
    if runFromSave then
        runSeed = savedRunSeed()
    end
    if runSeed == nil then
        runSeed = currentSeed()
        runFromSave = false
        saveRunSeed(runSeed)
    end
end

function apRunSeedForTesting(value)
    runSeed = value
    runFromSave = false
    seedlessWarned = false
    shipRefusal = nil
    shipAccepted = nil
    shipWarned = false
    held, heldIds, heldVictory = {}, {}, nil
end

local victories = {}
local goalAnnounced = false
local victoriesFor = nil

local function victoryKey(layout)
    return apNetSlotKey("ap_goalwin_" .. tostring(_G.apSeedFingerprint and apSeedFingerprint() or 0) .. "_" .. layout)
end

local function allLayouts()
    local layouts = {}
    local data = _G.apGameData or {}
    for _, ship in ipairs(apSeedShips()) do
        for index = 0, (ship.layouts or 1) - 1 do
            layouts[#layouts + 1] = ship.name .. ((data.variantSuffix or {})[index] or "")
        end
    end
    return layouts
end

-- Victories that counted are kept per seed, so a goal of several wins can span several sessions.
local function loadVictories()
    local contract = _G.apContractState
    if contract == nil or contract.connected ~= true or not _G.apNetRecall then
        return
    end
    local seed = apSeedFingerprint()
    if victoriesFor == seed then
        return
    end
    victoriesFor = seed
    for _, layout in ipairs(allLayouts()) do
        local ship = progressionShip(layout)
        if apNetRecall(victoryKey(ship)) == 1 then
            victories[ship] = true
        end
    end
end

local LEVELS = { any = 0, normal = 1, hard = 2 }

local function gameDifficulty()
    local ok, value = pcall(function()
        return Hyperspace.Settings.difficulty
    end)
    return (ok and tonumber(value)) or 0
end

function apAdvancedEditionOff()
    local ok, active = pcall(function()
        return Hyperspace.Settings.bDlcEnabled
    end)
    return ok and active == false
end

local function difficultyEnough()
    local goal = _G.apGoal and _G.apGoal() or nil
    local required = LEVELS[(goal or {}).difficulty or "any"] or 0
    if required == 0 then
        return true, required
    end
    return gameDifficulty() >= required, required
end

local DIFFICULTY_NAME = { [0] = "difficulty.easy", [1] = "difficulty.normal", [2] = "difficulty.hard" }

function apGoalArchives()
    local goal = _G.apGoal and _G.apGoal() or nil
    local requested = (goal or {}).archives or 0
    if requested <= 0 then
        return nil
    end
    return requested
end

function apReceivedArchives()
    return ((_G.apInventory or {}).archives) or 0
end

function apGoalDifficulty()
    local goal = _G.apGoal and _G.apGoal() or nil
    local requested = (goal or {}).difficulty or "any"
    if requested == "any" then
        return nil
    end
    return apT(DIFFICULTY_NAME[LEVELS[requested]] or "difficulty.normal")
end

local function archivesMissing()
    local archives = apGoalArchives()
    if archives == nil then
        return 0
    end
    return math.max(0, archives - apReceivedArchives())
end

function apGoalArchivesMissing()
    return archivesMissing()
end

local function goalIsReached()
    loadVictories()
    local goal = _G.apGoal and _G.apGoal() or nil
    if type(goal) ~= "table" or goal.kind ~= "victories" then
        return false, 0
    end

    local archives = apGoalArchives()
    if archives ~= nil and apReceivedArchives() < archives then
        local counted = 0
        if goal.layouts ~= nil then
            for _, blueprint in ipairs(goal.layouts) do
                if victories[blueprint] then counted = counted + 1 end
            end
        else
            for _ in pairs(victories) do counted = counted + 1 end
        end
        return false, counted
    end

    local counted = 0
    if goal.layouts ~= nil then
        for _, blueprint in ipairs(goal.layouts) do
            if victories[blueprint] then
                counted = counted + 1
            end
        end
        return counted >= #goal.layouts, counted
    end

    for _ in pairs(victories) do
        counted = counted + 1
    end
    return counted >= (goal.count or 1), counted
end

-- Would a victory with this layout move the goal on? Not once its ship or layout has counted, nor when the goal
-- names other layouts, nor when enough victories are in (the Archives may still be missing).
function apVictoryStillCounts(layout)
    loadVictories()
    local goal = _G.apGoal and _G.apGoal() or nil
    if type(goal) ~= "table" or goal.kind ~= "victories" or layout == nil then
        return false
    end
    if victories[progressionShip(layout)] then
        return false
    end
    if goal.layouts ~= nil then
        for _, blueprint in ipairs(goal.layouts) do
            if blueprint == layout then return true end
        end
        return false
    end
    local counted = 0
    for _ in pairs(victories) do counted = counted + 1 end
    return counted < (goal.count or 1)
end

function apGoalWonWith()
    loadVictories()
    local won = {}
    for layout in pairs(victories) do
        won[#won + 1] = layout
    end
    table.sort(won)
    return won
end

function apGoalProgress()
    local goal = _G.apGoal and _G.apGoal() or nil
    if type(goal) ~= "table" or goal.kind ~= "victories" then
        return nil
    end
    local reached, counted = goalIsReached()
    return {
        done = counted,
        total = goal.layouts and #goal.layouts or (goal.count or 1),
        reached = reached,
    }
end

-- Hyperspace achievements of the mod (its own page in the achievements menu): a counted victory, and the goal.
function apAwardAchievement(name)
    local ok, err = pcall(function()
        local tracker = Hyperspace.CustomAchievementTracker.instance
        if tracker:GetAchievementStatus(name) < 0 then
            tracker:SetAchievement(name, false)
            checkLog("achievement earned: " .. name)
        end
    end)
    if not ok then
        checkLog("achievement " .. tostring(name) .. " not set: " .. tostring(err))
    end
end

function apVictoryWith(layout)
    loadVictories()
    if layout == nil or victories[progressionShip(layout)] then
        return
    end
    local counts, refusal = apRunCounts()
    if not counts then
        if refusal == "unknown" then
            heldVictory = layout
        end
        return
    end
    if not apLayoutInSeed(layout) then
        checkLog("victory with " .. layout .. ", which is not in the seed: not counted")
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("goal.layout_outside"))
        end
        return
    end

    local enough, required = difficultyEnough()
    if not enough then
        checkLog(string.format("victory at difficulty %d, the goal requires %d: not counted",
            gameDifficulty(), required))
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("goal.too_easy", { difficulty = apGoalDifficulty() or "" }))
        end
        return
    end

    local ship = progressionShip(layout)
    victories[ship] = true
    if _G.apNetRemember then apNetRemember(victoryKey(ship), 1) end
    apAwardAchievement("ACH_AP_VICTORY")

    local reached, counted = goalIsReached()
    local goal = _G.apGoal and _G.apGoal() or nil
    local needed = goal and (goal.layouts and #goal.layouts or goal.count) or nil

    if needed then
        checkLog(string.format("victory %d/%d towards the goal", counted, needed))
    end

    if not reached or goalAnnounced then
        if needed and _G.apNotifyStatus then
            local missing = archivesMissing()
            if counted >= needed and missing > 0 then
                _G.apNotifyStatus(apT("goal.archives_missing", { n = missing, done = counted, total = needed }))
            else
                _G.apNotifyStatus(apT("goal.progress", { done = counted, total = needed }))
            end
        end
        return
    end

    checkLog("GOAL REACHED: declaring to the server")
    apDeclareGoal()
end

function apDeclareGoal()
    if goalAnnounced then
        return true
    end
    local reached = goalIsReached()
    if not reached then
        return false
    end
    apAwardAchievement("ACH_AP_GOAL")

    local goalSent = false
    if _G.apNetSendGoal then
        local ok, result = pcall(_G.apNetSendGoal)
        goalSent = ok and result ~= false
    end

    if goalSent then
        goalAnnounced = true
        checkLog("goal declared to the server")
    else
        checkLog("goal NOT declared: no connection, will retry on reconnect")
    end
    local notify = _G.apNotifyKept or _G.apNotifyStatus
    if notify then
        notify(apT(goalSent and "goal.reached" or "goal.not_sent"))
    end
    return goalSent
end

function apChecksForgetSeed()
    sent = {}
    unsent = {}
    unsentLoadedFor, unsentSaved = nil, false
    outOfSeed = {}
    victories = {}
    victoriesFor = nil
    goalAnnounced = false
    lastSector = nil
    checkLog("new seed: checks, victories and goal reset")
end

function apVictoriesResetForTesting()
    victories = {}
    victoriesFor = nil
    goalAnnounced = false
end

function apGoalStatus()
    local goal = _G.apGoal and _G.apGoal() or nil
    if goal == nil then
        checkLog("no known goal (offline)")
        return
    end
    local reached, counted = goalIsReached()
    local needed = goal.layouts and #goal.layouts or goal.count
    checkLog(string.format("goal: %d/%s victory(ies)%s", counted, tostring(needed),
        reached and " - REACHED" or ""))
    if goal.layouts then
        for _, blueprint in ipairs(goal.layouts) do
            checkLog("  " .. blueprint .. (victories[blueprint] and ": done" or ": pending"))
        end
    end
end

local function isOpenLead(key)
    if sent[key] then
        return false
    end
    return _G.apLocationNameFor and _G.apLocationNameFor(key) ~= nil
end

function apNextLeads(limit)
    limit = limit or 3
    local leads = {}

    local function add(key)
        if #leads < limit and isOpenLead(key) then
            leads[#leads + 1] = { key = key, name = _G.apLocationNameFor(key) }
        end
    end

    local ok = pcall(function()
        local layout = currentLayout()
        local starMap = Hyperspace.App.world.starMap
        local sector = math.floor(starMap.worldLevel) + 1

        if layout then
            for ahead = 0, 3 do
                add(progressionKey(layout, ":sector:" .. (sector + ahead)))
            end
        end

        for slot = 1, (_G.apShopSlotCount or 0) do
            add("shop:" .. slot)
        end

        if layout then
            add(progressionKey(layout, ":victory"))
        end
    end)

    if not ok then
        return {}
    end
    return leads
end

function apCheckStatus()
    local count = 0
    for _ in pairs(sent) do
        count = count + 1
    end
    checkLog(count .. " checks sent since the game started:")
    for id in pairs(sent) do
        checkLog("  " .. id)
    end
end

checkLog("check detection module loaded")

-- sector_skip: a layout that already reached the next sector in an earlier run may skip sectors 1 to 4. Their
-- first beacon becomes an exit: jump on at once for some scrap and one more pick in the start-of-run menu, or
-- explore as usual. Each layout's deepest sector
-- is kept in the profile.
local SKIP_LAST_SECTOR = 4
local SKIP_SCRAP = 60

local function skipOn()
    local value = _G.apSeedOption and apSeedOption("sector_skip")
    return value == 1 or value == true
end

local function runVariable(name)
    local ok, value = pcall(function() return Hyperspace.playerVariables[name] end)
    return ok and math.floor(tonumber(value) or 0) or 0
end

-- The offered beacon is known by its place on the map: FTL rebuilds the location objects, and during a jump
-- currentLoc is already the destination.
local function locKey(loc)
    local ok, x, y = pcall(function() return loc.loc.x, loc.loc.y end)
    if not ok or x == nil then
        return nil
    end
    return math.floor(x) * 10000 + math.floor(y)
end

local function isOfferedBeacon(loc)
    local key = locKey(loc)
    return key ~= nil and key == runVariable("ap_skip_loc") - 1
end

-- Refused (another beacon was chosen): the offered beacon stops being an exit for the rest of the sector.
local function withdrawOffer()
    Hyperspace.playerVariables.ap_skip_offered = 0
    pcall(function()
        local locations = Hyperspace.App.world.starMap.locations
        for i = 0, locations:size() - 1 do
            if isOfferedBeacon(locations[i]) then
                locations[i].beacon = false
            end
        end
    end)
    checkLog("sector skip refused: the offered beacon is no exit any more")
end

local function deepestReached(layout)
    local ok, value = pcall(function() return Hyperspace.metaVariables["ap_reached_" .. layout] end)
    return ok and math.floor(tonumber(value) or 0) or 0
end

function apSectorSkipArrive()
    local layout = currentLayout()
    if layout == nil then
        return
    end
    local sector = math.floor(Hyperspace.App.world.starMap.worldLevel) + 1
    if sector > deepestReached(layout) then
        Hyperspace.metaVariables["ap_reached_" .. layout] = sector
    end
    local previous = runVariable("ap_skip_sector")
    if sector == previous then
        Hyperspace.playerVariables.ap_skip_jumps = runVariable("ap_skip_jumps") + 1
        if runVariable("ap_skip_offered") == sector then
            withdrawOffer()
        end
        return
    end
    -- A new sector: the last one was skipped if the exit was taken from its first beacon.
    if runVariable("ap_skip_offered") == previous and previous > 0 and runVariable("ap_skip_jumps") == 0 then
        Hyperspace.ships.player:ModifyScrapCount(SKIP_SCRAP, false)
        _G.apLoadoutExtraPick = true
        checkLog("sector " .. previous .. " skipped, reward: " .. SKIP_SCRAP)
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("sector_skip.done", { n = previous, scrap = SKIP_SCRAP }))
        end
    end
    Hyperspace.playerVariables.ap_skip_sector = sector
    Hyperspace.playerVariables.ap_skip_jumps = 0
    if not skipOn() or sector > SKIP_LAST_SECTOR then
        return
    end
    local done = deepestReached(layout) > sector
        or apCheckAlreadySent(layout .. ":sector:" .. (sector + 1))
    if not done or (_G.apSectorLockedHere and apSectorLockedHere()) then
        return
    end
    local here = Hyperspace.App.world.starMap.currentLoc
    here.beacon = true
    Hyperspace.playerVariables.ap_skip_offered = sector
    -- Its place is taken on the next ticks: on arrival FTL has not laid out the new sector's map yet.
    Hyperspace.playerVariables.ap_skip_loc = 0
    checkLog("sector " .. sector .. " can be skipped: its first beacon is an exit")
    if _G.apNotifyStatus then
        _G.apNotifyStatus(apT("sector_skip.offered", { n = sector, scrap = SKIP_SCRAP }))
    end
end

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager.iShipId == 0 then
        apTry(TAG, apSectorSkipArrive)
    end
end)

-- A new run starts at its first beacon without a jump: that beacon is judged once the run is under way.
local skipStartTicks = 0
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    skipStartTicks = (skipStartTicks + 1) % 30
    if skipStartTicks ~= 0 or not inRun() then
        return
    end
    if runVariable("ap_skip_sector") == 0 then
        apTry(TAG, apSectorSkipArrive)
        return
    end
    -- While the offer stands (no jump yet in this sector), its beacon stays an exit: FTL builds the start beacon
    -- again as the run settles, which took the exit back.
    apTry(TAG, function()
        local sector = math.floor(Hyperspace.App.world.starMap.worldLevel) + 1
        local here = Hyperspace.App.world.starMap.currentLoc
        if here == nil or runVariable("ap_skip_offered") ~= sector or runVariable("ap_skip_sector") ~= sector
            or runVariable("ap_skip_jumps") ~= 0 or Hyperspace.ships.player.bJumping then
            return
        end
        if runVariable("ap_skip_loc") == 0 then
            Hyperspace.playerVariables.ap_skip_loc = (locKey(here) or -1) + 1
        end
        if here.beacon ~= true and isOfferedBeacon(here) and not apSectorLockedHere() then
            here.beacon = true
        end
    end)
end)

-- sector_locks: the exit of sector 4 (or 7) stays shut for a layout without its first (or second) Sector Pass,
-- and opens as soon as the pass comes in. The shut exit is written in the run's save by its place on the map:
-- a run continued after a restart starts on its beacon without a jump, and FTL builds the map again from the save,
-- so it is judged on the ticks too, not only on arrival.
-- Offline (the seed's options not in yet), the value written in this run's save while it was online is used:
-- a run started with a seed keeps its locks. A run that never saw a seed (vanilla, demo) is never locked.
local function rememberedOption(name, runKey)
    local value = _G.apSeedOption and apSeedOption(name)
    if value ~= nil then
        local on = not (value == 0 or value == false or value == "off")
        local code = on and 1 or 2
        pcall(function()
            if Hyperspace.playerVariables[runKey] ~= code then
                Hyperspace.playerVariables[runKey] = code
            end
        end)
        return on
    end
    return runVariable(runKey) == 1
end

local function locksOn()
    return rememberedOption("sector_locks", "ap_locks_known")
end

local function inventorySynced()
    return _G.apInventorySynced ~= nil and apInventorySynced()
end

-- The passes this run's layout held the last time the inventory was complete, kept in the run's save: offline,
-- the inventory may be empty, and those passes still count.
local function passesFor(layout)
    local have = (((_G.apInventory or {}).passes or {})[layout]) or 0
    if inventorySynced() then
        if layout == currentLayout() and runVariable("ap_pass_known") ~= have then
            pcall(function() Hyperspace.playerVariables.ap_pass_known = have end)
        end
        return have
    end
    if layout == currentLayout() then
        return runVariable("ap_pass_known")
    end
    return have
end

local function lockNeed(sector)
    return sector == 4 and 1 or (sector == 7 and 2 or 0)
end

local function currentSector()
    return math.floor(Hyperspace.App.world.starMap.worldLevel) + 1
end

-- hidden_flagship: the exit of sector 7 waits for the Flagship Coordinates, for every ship.
local function flagshipHidden()
    if not rememberedOption("hidden_flagship", "ap_flagship_known") then
        return false
    end
    if not inventorySynced() then
        return runVariable("ap_flagship_have") ~= 1
    end
    local found = (_G.apInventory or {}).flagship == true
    if runVariable("ap_flagship_have") ~= (found and 1 or 0) then
        pcall(function() Hyperspace.playerVariables.ap_flagship_have = found and 1 or 0 end)
    end
    return not found
end

local function flagshipLockedHere()
    return currentSector() == 7 and flagshipHidden()
end

-- True while this run's layout lacks the pass to leave this sector: a sector skip offer must not open it either.
function apSectorLockedHere()
    if flagshipLockedHere() then
        return true
    end
    if not locksOn() then
        return false
    end
    local layout = currentLayout()
    local need = lockNeed(currentSector())
    return layout ~= nil and need > 0 and passesFor(layout) < need
end

local function isLockedBeacon(loc)
    local key = locKey(loc)
    return key ~= nil and key == runVariable("ap_lock_loc") - 1
end

local function forEachLocation(fn)
    pcall(function()
        local locations = Hyperspace.App.world.starMap.locations
        for i = 0, locations:size() - 1 do
            fn(locations[i])
        end
    end)
end

local function openLockedExit()
    forEachLocation(function(loc)
        if isLockedBeacon(loc) then
            loc.beacon = true
        end
    end)
    local here = Hyperspace.App.world.starMap.currentLoc
    if here ~= nil and isLockedBeacon(here) then
        here.beacon = true
    end
    Hyperspace.playerVariables.ap_lock_loc = 0
    Hyperspace.playerVariables.ap_lock_sector = 0
end

-- Said once the inventory is in: before that, a pass may only be on its way (a run continued after a restart).
local lockWarned = false

local offlineWarned = false

local function warnLock(sector)
    -- Offline: the passes cannot come in, so the player is told to connect again.
    if _G.apSeedLoaded and apSeedLoaded() then
        offlineWarned = false
    elseif not lockWarned and not offlineWarned then
        offlineWarned = true
        if _G.apNotifyWarning then
            _G.apNotifyWarning(apT("sector_locks.offline"))
        end
        return
    end
    if lockWarned or not inventorySynced() then
        return
    end
    lockWarned = true
    if _G.apNotifyWarning then
        if flagshipLockedHere() then
            _G.apNotifyWarning(apT("flagship.hidden"))
        else
            _G.apNotifyWarning(apT("sector_locks.closed", { n = lockNeed(sector), sector = sector }))
        end
    end
end

function apSectorLockArrive()
    -- Written down while the seed is known, for a run played offline later.
    locksOn()
    flagshipHidden()
    local layoutNow = currentLayout()
    if layoutNow ~= nil then
        passesFor(layoutNow)
    end
    local sector = currentSector()
    local lockedIn = runVariable("ap_lock_sector")
    if lockedIn ~= 0 and lockedIn ~= sector then
        -- A new sector: the lock of the last one is over.
        Hyperspace.playerVariables.ap_lock_loc = 0
        Hyperspace.playerVariables.ap_lock_sector = 0
        lockedIn = 0
    end
    if lockedIn ~= 0 then
        -- Offline, or before the server has sent every item again, only the passes this run had the last time the
        -- inventory was complete count (passesFor): a pass on its way does not open the exit yet.
        if not apSectorLockedHere() then
            openLockedExit()
            checkLog("sector exit opened: the pass came in")
            if _G.apNotifyStatus and lockWarned then
                _G.apNotifyStatus(apT(sector == 7 and (_G.apInventory or {}).flagship and "flagship.found"
                    or "sector_locks.open"))
            end
            lockWarned = false
            return
        end
        warnLock(sector)
        -- Still locked: whatever FTL rebuilt from the save stays shut.
        local here = Hyperspace.App.world.starMap.currentLoc
        if here ~= nil and here.beacon == true and isLockedBeacon(here) then
            here.beacon = false
        end
        -- An event can warp the ship to a secret sector with the same number (the Crystal sector, Multiverse's
        -- warps): a new map, whose exit is somewhere else. It is shut too.
        if here ~= nil and here.beacon == true and apSectorLockedHere() then
            here.beacon = false
            Hyperspace.playerVariables.ap_lock_loc = (locKey(here) or -1) + 1
            checkLog("sector " .. sector .. " exit shut again: a new map in the same sector")
        end
        forEachLocation(function(loc)
            if loc.beacon == true and isLockedBeacon(loc) then
                loc.beacon = false
            end
        end)
        return
    end
    local here = Hyperspace.App.world.starMap.currentLoc
    if here == nil or here.beacon ~= true or not apSectorLockedHere() then
        return
    end
    here.beacon = false
    Hyperspace.playerVariables.ap_lock_loc = (locKey(here) or -1) + 1
    Hyperspace.playerVariables.ap_lock_sector = sector
    lockWarned = false
    checkLog("sector " .. sector .. " exit shut: " .. (flagshipLockedHere() and "the Flagship is hidden"
        or (tostring(currentLayout()) .. " needs Sector Pass " .. lockNeed(sector))))
    warnLock(sector)
end

local lockTicks = 0
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    lockTicks = (lockTicks + 1) % 60
    if lockTicks ~= 0 or not inRun() then
        return
    end
    local ok, jumping = pcall(function() return Hyperspace.ships.player.bJumping end)
    if ok and jumping ~= true then
        apTry(TAG, apSectorLockArrive)
    end
end)

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager.iShipId == 0 then
        apTry(TAG, apSectorLockArrive)
    end
end)

-- A run that does not count says so for as long as it lasts, in the same few words as the hangar's marks.
local REFUSED_MARKS = { not_received = "run.refused.no_key", not_in_seed = "run.refused.not_in_seed" }

local function drawRefusedRun()
    if _G.apDashboardOpen and apDashboardOpen() then
        return
    end
    local key = inRun() and REFUSED_MARKS[shipRefusal or savedShipRefusal() or ""]
    if not key then
        return
    end
    local label = apT(key)
    local width = apUi.width(14, label) + 32
    local x = (1280 - width) / 2
    apUi.rect(x, 90, width, 40, "window", 0.95)
    apUi.outline(x, 90, width, 40, "warn", 2)
    apUi.textCenter(14, 640, 98, width - 16, "warn", label)
end

script.on_render_event(Defines.RenderEvents.GUI_CONTAINER, function() end, function()
    apTry(TAG, drawRefusedRun)
end)
