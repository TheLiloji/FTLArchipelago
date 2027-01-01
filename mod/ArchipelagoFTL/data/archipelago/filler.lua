local TAG = "[AP-filler] "

local function fillerLog(message)
    log(TAG .. message)
end

local pending = {}

local toldCrewFull = false

-- Resources whose delivery waits (a full crew): logged once, until one goes through.
local deferredLogged = {}

-- Game ticks left before the next trap may spring (about ten seconds of play between two traps).
local TRAP_GAP_TICKS = 600
local trapGapTicks = 0

local RESOURCE_DELIVERY = {
    scrap = function(player, n)
        player:ModifyScrapCount(n, false)
        return "filler.scrap", { n = n }
    end,
    fuel = function(player, n)
        player.fuel_count = player.fuel_count + n
        return "filler.fuel", { n = n }
    end,
    missiles = function(player, n)
        player:ModifyMissileCount(n)
        return "filler.missiles", { n = n }
    end,
    drone_parts = function(player, n)
        player:ModifyDroneCount(n)
        return "filler.drone_parts", { n = n }
    end,
    hull = function(player, n)
        player:DamageHull(-n, true)
        return "filler.hull", { n = n }
    end,
    crew = function(player, n)
        local added = 0
        for _ = 1, n do
            if player:IsCrewFull() then
                -- Retried at every delivery pass: the log says it once, not every few seconds.
                if not deferredLogged.crew then
                    fillerLog("crew full: " .. (n - added) .. " crew member(s) not delivered")
                end
                -- Tried again at every delivery pass: said for the first try only.
                if added == 0 and not toldCrewFull and _G.apNotifyStatus then
                    toldCrewFull = true
                    apNotifyStatus(apT("crew.waiting.new"))
                end
                break
            end
            local room = apRandomRoomId(player)
            if room == nil then
                break
            end
            player:AddCrewMemberFromString("", "human", false, room, false, math.random(0, 1) == 1)
            added = added + 1
        end
        if added == 0 then
            return nil
        end
        toldCrewFull = false
        return "filler.crew", { n = added }
    end,
}

local TRAP_LIMITS = {
    hullFloor = 3,
    fuelFloor = 2,
    systemFloor = 1,
    pursuitCeiling = 6,
    boardingCrewFloor = 2,
    fightTrapCeiling = 2,
    -- Air and a hole in the hull together kill a crew at a quiet beacon, with nothing to react to.
    drainAirWithBreach = 40,
    breachAirFloor = 40,
    -- After a drain, a crew member this hurt gets enough air back where they stand: it hurts, it does not kill.
    drainGuardSeconds = 120,
    drainGuardHealth = 0.35,
    drainGuardAir = 10,
}

_G.apTrapLimits = TRAP_LIMITS

-- The ship's air in percent, nil without an oxygen system.
local function shipAir(player)
    local oxygen = player.oxygenSystem
    if oxygen == nil then
        return nil
    end
    local levels = oxygen.oxygenLevels
    if levels:size() == 0 then
        return nil
    end
    local total = 0
    for room = 0, levels:size() - 1 do
        total = total + levels[room]
    end
    return total / levels:size()
end

local function hullBreached(player)
    local ok, breached = pcall(function() return player.ship:GetHullBreaches(true):size() > 0 end)
    return ok and breached
end

local drainGuardTicks = 0

local function guardCrewFromDrain(player)
    local oxygen = player.oxygenSystem
    local crew = player.vCrewList
    if oxygen == nil then
        return
    end
    local levels = oxygen.oxygenLevels
    for i = 0, crew:size() - 1 do
        local member = crew[i]
        local room = member ~= nil and member.iRoomId or -1
        if member ~= nil and member.iShipId == 0 and not member.bDead and room >= 0 and room < levels:size()
            and member.health.first < member.health.second * TRAP_LIMITS.drainGuardHealth
            and levels[room] < TRAP_LIMITS.drainGuardAir then
            oxygen:ModifyRoomOxygen(room, TRAP_LIMITS.drainGuardAir - levels[room])
        end
    end
end

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    if drainGuardTicks <= 0 then
        return
    end
    drainGuardTicks = drainGuardTicks - 1
    if drainGuardTicks % 10 == 0 and Hyperspace.ships.player ~= nil then
        apTry(TAG, guardCrewFromDrain, Hyperspace.ships.player)
    end
end)

-- A room is named by the system in it: a number means nothing to the player. Nil for a room with none.
local function roomSystem(player, room)
    local ok, label = pcall(function()
        local list = player.vSystemList
        for i = 0, list:size() - 1 do
            local system = list[i]
            if system ~= nil and math.floor(system.roomId) == room then
                return apSystemLabel(Hyperspace.ShipSystem.SystemIdToName(system.iSystemType))
            end
        end
        return nil
    end)
    return ok and label or nil
end

local function where(player, room, systemKey, aboardKey)
    local system = roomSystem(player, room)
    if system ~= nil then
        return systemKey, { system = system }
    end
    return aboardKey, {}
end

local TRAP_DELIVERY = {
    fire = function(player)
        local room = apRandomRoomId(player)
        if room == nil then
            return nil
        end
        player:StartFire(room)
        return where(player, room, "trap.fire.system", "trap.fire.aboard")
    end,
    -- A breach the game draws in a room, the way a hit opens one; a damage with no damage points opens none.
    -- BreachRandomHull says nothing back in Lua (seen in game): one call, one breach.
    breach = function(player)
        if (shipAir(player) or 100) < TRAP_LIMITS.breachAirFloor then
            return nil
        end
        local room = apRandomRoomId(player)
        if room ~= nil then
            local ok = pcall(function() player.ship:BreachRandomHull(room) end)
            if ok then
                -- Told like the power surge, by a message box: a breach alone is easy to miss.
                pcall(function()
                    Hyperspace.CustomEventsParser.GetInstance():LoadEvent(Hyperspace.App.world, "AP_TRAP_BREACH", false, -1)
                end)
                return "trap.breach", { room = room }
            end
        end
        local damage = Hyperspace.Damage()
        damage.iDamage = 0
        damage.breachChance = 100
        damage.bFriendlyFire = true
        damage.ownerId = 0
        player:DamageArea(player:GetRandomRoomCenter(), damage, true)
        return "trap.breach"
    end,
    boarding = function(player)
        local alive = 0
        local crew = player.vCrewList
        for i = 0, crew:size() - 1 do
            local member = crew[i]
            if member ~= nil and member.iShipId == 0 and not member.bDead then
                alive = alive + 1
            end
        end
        if alive < TRAP_LIMITS.boardingCrewFloor then
            return nil
        end

        local room = apRandomRoomId(player)
        if room == nil then
            return nil
        end
        local ok = pcall(function()
            player:AddCrewMemberFromString("", "mantis", true, room, false, true)
        end)
        if not ok then
            return nil
        end
        return where(player, room, "trap.boarding.system", "trap.boarding.aboard")
    end,
    fuel_leak = function(player)
        local available = player.fuel_count - TRAP_LIMITS.fuelFloor
        if available <= 0 then
            return nil
        end
        local lost = math.min(available, 5)
        player.fuel_count = player.fuel_count - lost
        return "trap.fuel_leak", { n = lost }
    end,
    system_damage = function(player)
        local candidates = {}
        local systems = player.vSystemList
        for i = 0, systems:size() - 1 do
            local system = systems[i]
            if system ~= nil and system.healthState.first > TRAP_LIMITS.systemFloor then
                candidates[#candidates + 1] = system
            end
        end
        if #candidates == 0 then
            return nil
        end
        local target = candidates[math.random(1, #candidates)]
        local amount = math.min(2, target.healthState.first - TRAP_LIMITS.systemFloor)
        target:AddDamage(amount)
        return "trap.system_damage",
            { system = _G.apSystemLabel and _G.apSystemLabel(target.name) or tostring(target.name),
              n = amount }
    end,
    -- Every room loses its air at once and the oxygen system fills the ship again. Never without a working
    -- oxygen system: the crew would have nothing left to breathe, so a fire takes its place and the player is
    -- told why. With the hull breached, each room keeps some air.
    o2_drain = function(player)
        local oxygen = player.oxygenSystem
        if oxygen == nil or not oxygen:Functioning() then
            local room = apRandomRoomId(player)
            if room == nil then
                return nil
            end
            player:StartFire(room)
            return "trap.o2_drain.down", {}
        end
        local breached = hullBreached(player)
        local floor = breached and TRAP_LIMITS.drainAirWithBreach or 0
        -- Not EmptyOxygen: Hyperspace makes it do nothing outside the ship builder (seen in game).
        local levels = oxygen.oxygenLevels
        for room = 0, levels:size() - 1 do
            oxygen:ModifyRoomOxygen(room, -math.max(0, levels[room] - floor))
        end
        drainGuardTicks = TRAP_LIMITS.drainGuardSeconds * 60
        return breached and "trap.o2_drain.breach" or "trap.o2_drain"
    end,
    hull_damage = function(player)
        local hull = player.ship.hullIntegrity
        local amount = math.min(2, hull.first - TRAP_LIMITS.hullFloor)
        if amount <= 0 then
            return nil
        end
        player:DamageHull(amount, true)
        return "trap.hull_damage", { n = amount }
    end,
    fleet_advance = function()
        local starMap = Hyperspace.App.world.starMap
        if _G.apTrapFleetPushes >= TRAP_LIMITS.pursuitCeiling then
            return nil
        end
        _G.apTrapFleetPushes = _G.apTrapFleetPushes + 1
        starMap:ModifyPursuit(1)
        return "trap.fleet_advance"
    end,
    -- Armed now, sprung at the next beacon with a hostile ship: an anti-ship battery joins that fight.
    asb = function()
        return apArmFightTrap("asb") and "trap.asb" or nil
    end,
    -- Same wait: the enemy of the next fight unleashes a Flagship power surge, its lasers or its drones.
    power_surge = function()
        return apArmFightTrap("power_surge") and "trap.power_surge" or nil
    end,
    -- Same wait: the next fight's beacon gets a hazard it did not have (nebula, ion storm, asteroids, sun, pulsar).
    hazard = function()
        return apArmFightTrap("hazard") and "trap.hazard" or nil
    end,
    -- Same wait: the next enemy raises a Zoltan super shield over its own shields.
    super_shield = function()
        return apArmFightTrap("super_shield") and "trap.super_shield" or nil
    end,
    -- Same wait: in the next fight, the enemy takes one of your crew over for a while.
    mind_control = function()
        return apArmFightTrap("mind_control") and "trap.mind_control" or nil
    end,
    -- Same wait: in the next fight, the enemy hacks one of your systems for a few seconds.
    hacking = function()
        return apArmFightTrap("hacking") and "trap.hacking" or nil
    end,
}

-- Fight traps wait in the profile, at most fightTrapCeiling of each kind: one armed when a run ends waits for
-- the first fight of the next run.
local FIGHT_TRAPS = {
    { name = "asb", events = { "AP_TRAP_ASB" } },
    { name = "power_surge", events = { "AP_TRAP_SURGE_LASER", "AP_TRAP_SURGE_DRONES" },
      early = { "AP_TRAP_SURGE_LASER_LIGHT", "AP_TRAP_SURGE_DRONES_LIGHT" } },
    -- Its events depend on the beacon: a hazard it does not have yet.
    { name = "hazard" },
    { name = "super_shield", events = { "AP_TRAP_SUPER_SHIELD" }, early = { "AP_TRAP_SUPER_SHIELD_LIGHT" } },
    -- These two are done by the mod (start), their event only tells the player. Nobody to take over or nothing
    -- to hack: the trap waits for another fight.
    { name = "mind_control", events = { "AP_TRAP_MIND_CONTROL" }, start = "mind_control" },
    { name = "hacking", events = { "AP_TRAP_HACKING" }, start = "hacking" },
}

-- Armed, not sprung: they need no breather after another trap.
local IS_FIGHT_TRAP = {}
for _, trap in ipairs(FIGHT_TRAPS) do
    IS_FIGHT_TRAP[trap.name] = true
end

-- Sectors 1 and 2: a ship there cannot take a Flagship surge, it gets a lighter one.
local EARLY_SECTORS = 2

function apFightTrapArmed(name)
    local ok, value = pcall(function() return Hyperspace.metaVariables["ap_trap_" .. name] end)
    return ok and math.floor(tonumber(value) or 0) or 0
end

local function setFightTrapArmed(name, n)
    pcall(function() Hyperspace.metaVariables["ap_trap_" .. name] = n end)
end

function apArmFightTrap(name)
    local armed = apFightTrapArmed(name)
    if armed >= TRAP_LIMITS.fightTrapCeiling then
        return false
    end
    setFightTrapArmed(name, armed + 1)
    return true
end

function apTrapAsbArmed()
    return apFightTrapArmed("asb")
end

_G.apTrapFleetPushes = 0

local TRAP_TITLES = {
    fire = "trap.title.fire", breach = "trap.title.breach", fuel_leak = "trap.title.fuel_leak",
    system_damage = "trap.title.system_damage", fleet_advance = "trap.title.fleet_advance",
    hull_damage = "trap.title.hull_damage", boarding = "trap.title.boarding", asb = "trap.title.asb",
    power_surge = "trap.title.power_surge", hazard = "trap.title.hazard", o2_drain = "trap.title.o2_drain",
    super_shield = "trap.title.super_shield", mind_control = "trap.title.mind_control", hacking = "trap.title.hacking",
}

local TRAP_FALLBACK_ORDER = { "fire", "breach", "system_damage", "fuel_leak" }

local function springTrap(player, wanted)
    local order = { wanted }
    for _, name in ipairs(TRAP_FALLBACK_ORDER) do
        if name ~= wanted then
            order[#order + 1] = name
        end
    end
    for _, name in ipairs(order) do
        local effect = TRAP_DELIVERY[name]
        if effect ~= nil then
            local ok, key, params = pcall(effect, player)
            if ok and key ~= nil then
                if name ~= wanted then
                    fillerLog(string.format(
                        "trap %s impossible (floor reached), falling back to %s", wanted, name))
                end
                return key, params
            end
        end
    end
    return nil
end

function apRandomRoomId(shipManager)
    local rooms = shipManager.ship.vRoomList
    local count = rooms:size()
    if count == 0 then
        return nil
    end
    return math.floor(rooms[math.random(0, count - 1)].iRoomId)
end

local CONSUMABLE_KINDS = { filler = true, trap = true }
local RUN_START_RESOURCES = { scrap = true }

function apQueueItem(descriptor)
    if type(descriptor) ~= "table" or descriptor.kind == nil then
        fillerLog("invalid descriptor ignored")
        return false
    end
    -- Every scrap item of the seed counts toward Run Start Scrap, replayed or not: it is given once, but
    -- a share of it comes back at the start of every run.
    if descriptor.kind == "filler" and RUN_START_RESOURCES[descriptor.res] and type(_G.apInventory) == "table" then
        _G.apInventory.scrapReceived = (_G.apInventory.scrapReceived or 0) + (descriptor.n or 0)
    end
    if descriptor.isReplay and CONSUMABLE_KINDS[descriptor.kind] then
        fillerLog("already consumed in a previous session: "
            .. tostring(descriptor.res or descriptor.eff or descriptor.kind))
        return false
    end
    -- The server sends everything again after a reconnect: an item still waiting here is not queued twice.
    if descriptor.index ~= nil then
        for _, waiting in ipairs(pending) do
            if waiting.index == descriptor.index then
                return false
            end
        end
    end
    pending[#pending + 1] = descriptor
    fillerLog(string.format("queued: %s (%d in queue)",
        descriptor.res or descriptor.eff or descriptor.kind, #pending))
    return true
end

-- Queued since the last delivery round (every 120 ticks): the toasts wait for it, so a burst split over two rounds
-- still makes one line.
function apFillerFreshCount()
    local fresh = 0
    for _, descriptor in ipairs(pending) do
        if not descriptor.tried then fresh = fresh + 1 end
    end
    return fresh
end

-- A ship key still in the queue is received but not in the inventory yet.
function apFillerShipsWaiting()
    for _, descriptor in ipairs(pending) do
        if descriptor.kind == "ship" then
            return true
        end
    end
    return false
end

local SHIPLESS_KINDS = { ship = true, cap = true, start = true, archive = true, hat = true, pass = true }
local CATALOG_KINDS = { shop = true, crew = true }

local function noRunStarted()
    local ok, started = pcall(function() return Hyperspace.App.world.bStartedGame == true end)
    return ok and not started
end

-- Multiverse's first event takes all scrap and fuel (game_mv.lua names it): what the seed gives at the start of a
-- run waits for it, or it would be wiped. Kept in the run's save, set for a new run only.
-- A continued run still waiting at the start beacon with no fuel has been wiped already: the event ran before the
-- save and the hook never sees it. Waiting for the first jump would block the run for good, since nothing can jump
-- without fuel. A new run is left alone: Multiverse empties the tank before its event, which then takes the rest.
local continuedRun = false

local function startWipeDue()
    local ok, due = pcall(function() return Hyperspace.playerVariables.ap_start_wipe_due end)
    if not ok or math.floor(tonumber(due) or 0) ~= 1 then return false end
    local seen, empty = pcall(function()
        local player = Hyperspace.ships.player
        return continuedRun and Hyperspace.App.world.bStartedGame and player ~= nil
            and (tonumber(player.fuel_count) or 1) <= 0
    end)
    if seen and empty then
        pcall(function() Hyperspace.playerVariables.ap_start_wipe_due = 0 end)
        fillerLog("start event already over (no fuel left): run start resources can come")
        return false
    end
    return true
end

if _G.apStartWipeEvent then
    script.on_init(function(newGame)
        continuedRun = not newGame
        if newGame then
            pcall(function() Hyperspace.playerVariables.ap_start_wipe_due = 1 end)
        end
    end)
    local function wipeOver()
        if startWipeDue() then
            pcall(function() Hyperspace.playerVariables.ap_start_wipe_due = 0 end)
            fillerLog("start event over: run start resources can come")
        end
    end
    script.on_game_event(_G.apStartWipeEvent, false, wipeOver)
    -- A start that skips the event never blocks the run for good: the first jump ends the wait.
    script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
        if shipManager.iShipId == 0 then
            wipeOver()
        end
    end)
end

local function safeToDeliver()
    local ok, safe = pcall(function()
        local world = Hyperspace.App.world
        if not world.bStartedGame or startWipeDue() then
            return false
        end
        -- A run over shows its end screen: an item delivered now would be lost with it, it waits for the next run.
        if _G.apRunOver and apRunOver() then
            return false
        end
        local player = Hyperspace.ships.player
        if player == nil or player.bDestroyed then
            return false
        end
        -- A ship that is not hostile (a guard, a trader, a quest giver) is not a fight.
        local enemy = Hyperspace.ships.enemy
        return enemy == nil or enemy._targetable.hostile == false
    end)
    return ok and safe
end

local function markProcessed(descriptor)
    if descriptor.index ~= nil and _G.apNetItemDelivered then
        _G.apNetItemDelivered(descriptor.index)
    end
end

local function deliverOne(descriptor)
    local player = Hyperspace.ships.player
    local amount = descriptor.n or 1

    if descriptor.kind == "filler" then
        local deliver = RESOURCE_DELIVERY[descriptor.res]
        if deliver == nil then
            fillerLog("unknown resource: " .. tostring(descriptor.res))
            return false
        end
        local key, params = deliver(player, amount)
        if key == nil then
            if not deferredLogged[descriptor.res] then
                deferredLogged[descriptor.res] = true
                fillerLog("delivery deferred: " .. tostring(descriptor.res) .. " (said once until it goes through)")
            end
            return false, "retry"
        end
        deferredLogged[descriptor.res] = nil
        fillerLog("delivered: " .. key)
        if _G.apNotifyItem then
            _G.apNotifyItem(descriptor.display or apT(key, params), descriptor.sender,
                descriptor.sender == nil and not _G.apSoloEnabled)
        end
        return true
    end

    -- Magic Hat (Multiverse): the destinations this item opens, kept for this run and the next ones.
    if descriptor.kind == "hat" then
        local inventory = _G.apInventory
        if inventory == nil then
            return false
        end
        inventory.hat = inventory.hat or {}
        for _, key in ipairs(descriptor.hat or {}) do
            inventory.hat[tostring(key)] = true
        end
        fillerLog("magic hat: " .. table.concat(descriptor.hat or {}, ", "))
        if _G.apSyncMagicHat then
            apTry(TAG, apSyncMagicHat)
        end
        if _G.apNotifyItem and not descriptor.isReplay then
            _G.apNotifyItem(descriptor.display or apT("gift.something"), descriptor.sender,
                descriptor.sender == nil and not _G.apSoloEnabled)
        end
        return true
    end

    -- sector_locks: one more pass for this layout, kept for this run and the next ones.
    if descriptor.kind == "pass" then
        local inventory = _G.apInventory
        if inventory == nil or descriptor.bp == nil then
            return false
        end
        inventory.passes = inventory.passes or {}
        -- The same item sent again (a reconnection) is the same pass, not a second one.
        inventory.passIndices = inventory.passIndices or {}
        if descriptor.index ~= nil and inventory.passIndices[descriptor.index] then
            return true
        end
        if descriptor.index ~= nil then
            inventory.passIndices[descriptor.index] = true
        end
        inventory.passes[descriptor.bp] = (inventory.passes[descriptor.bp] or 0) + 1
        fillerLog("sector pass: " .. descriptor.bp .. " x" .. inventory.passes[descriptor.bp])
        if _G.apNotifyItem and not descriptor.isReplay then
            _G.apNotifyItem(descriptor.display or apT("gift.something"), descriptor.sender,
                descriptor.sender == nil and not _G.apSoloEnabled)
        end
        return true
    end

    -- flagship_sabotage_items: one more step of sabotage on the Flagship, for this run and the next ones.
    if descriptor.kind == "sabotage" then
        local inventory = _G.apInventory
        if inventory == nil then
            return false
        end
        -- The same item sent again (a reconnection) is the same step, not a second one.
        inventory.sabotageIndices = inventory.sabotageIndices or {}
        if descriptor.index ~= nil and inventory.sabotageIndices[descriptor.index] then
            return true
        end
        if descriptor.index ~= nil then
            inventory.sabotageIndices[descriptor.index] = true
        end
        inventory.sabotage = (inventory.sabotage or 0) + 1
        fillerLog("flagship sabotage x" .. inventory.sabotage)
        if _G.apNotifyItem and not descriptor.isReplay then
            _G.apNotifyItem(descriptor.display or apT("gift.something"), descriptor.sender,
                descriptor.sender == nil and not _G.apSoloEnabled)
        end
        return true
    end

    -- hidden_flagship: the coordinates open the exit of sector 7 for every ship.
    if descriptor.kind == "flagship" then
        local inventory = _G.apInventory
        if inventory == nil then
            return false
        end
        inventory.flagship = true
        fillerLog("flagship coordinates received")
        if _G.apNotifyItem and not descriptor.isReplay then
            _G.apNotifyItem(descriptor.display or apT("gift.something"), descriptor.sender,
                descriptor.sender == nil and not _G.apSoloEnabled)
        end
        return true
    end

    if descriptor.kind == "archive" then
        local inventory = _G.apInventory
        if inventory == nil then
            return false
        end
        inventory.archives = (inventory.archives or 0) + (descriptor.n or 1)
        fillerLog("archive: " .. inventory.archives)
        if _G.apNotifyStatus and not descriptor.isReplay then
            local total = _G.apGoalArchives and _G.apGoalArchives() or nil
            local key = "archive.received.alone"
            if total ~= nil then
                key = inventory.archives > total and "archive.received.extra" or "archive.received"
            end
            _G.apNotifyStatus(apT(key, { done = inventory.archives, total = total or 0 }))
        end
        if _G.apDeclareGoal then
            apTry(TAG, _G.apDeclareGoal)
        end
        return true
    end

    if descriptor.kind == "ship" or descriptor.kind == "cap" or descriptor.kind == "start" then
        if _G.apInventoryAdd == nil then
            fillerLog("inventory.lua missing: inventory item ignored")
            return false
        end
        if not _G.apInventoryAdd(descriptor) then
            return false
        end
        if _G.apNotifyItem and not descriptor.isReplay then
            local name = descriptor.display
            -- A Head Start's item name is English: the game's own name of the system reads in every language.
            if descriptor.kind == "start" and descriptor.sys ~= nil and descriptor.sys ~= "reactor"
                and _G.apSystemLabel then
                name = apSystemLabel(descriptor.sys)
            end
            if name == nil and descriptor.bp ~= nil then
                name = _G.apShipLabel and _G.apShipLabel(descriptor.bp) or descriptor.bp
            end
            if name == nil and descriptor.sys ~= nil then
                name = _G.apSystemLabel and _G.apSystemLabel(descriptor.sys) or descriptor.sys
            end
            if name ~= nil and _G.apHumaniseId and name:find("%u[%u%d]*_[%u%d_]+") then
                name = _G.apHumaniseId(name)
            end
            if descriptor.kind == "start" and _G.apNotifyStatus then
                _G.apNotifyStatus(apT("start.received", { item = tostring(name) }))
            else
                _G.apNotifyItem(name, descriptor.sender, descriptor.sender == nil and not _G.apSoloEnabled)
            end
        end
        return true
    end

    if descriptor.kind == "weapon" or descriptor.kind == "drone" or descriptor.kind == "augment" then
        if _G.apDeliverEquipment == nil then
            fillerLog("equipment.lua missing: equipment item ignored")
            return false
        end
        return _G.apDeliverEquipment(descriptor)
    end

    if descriptor.kind == "crew" and tonumber(descriptor.tiers) ~= nil then
        local inventory = _G.apInventory
        if inventory == nil or type(descriptor.race) ~= "string" then
            return false
        end
        inventory.crewProgress = inventory.crewProgress or {}
        local progress = inventory.crewProgress[descriptor.race] or { n = 0 }
        progress.n = progress.n + 1
        progress.skill = descriptor.skill
        inventory.crewProgress[descriptor.race] = progress
        local name = _G.apRaceLabel and _G.apRaceLabel(descriptor.race) or descriptor.race
        fillerLog("progressive crew member " .. descriptor.race .. ": tier " .. progress.n)
        if descriptor.isReplay then
            return true
        end
        local copies = _G.apRunStartCopies and apRunStartCopies() or 2
        local key = progress.n > copies and "crew.progress.expert"
            or progress.n == copies and "crew.progress.menu" or "crew.progress.later"
        if progress.n == 1 and not descriptor.noDelivery and _G.apRecruitCrew then
            local aboard, reason = _G.apRecruitCrew(descriptor.race, nil)
            if aboard then
                key = "crew.progress.aboard"
            elseif reason == "crew full" and _G.apOweCrew then
                apOweCrew(descriptor.race, nil)
                key = "crew.waiting"
            end
        end
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT(key, { name = tostring(name), n = progress.n, total = copies }))
        end
        return true
    end

    if descriptor.kind == "crew" then
        local inventory = _G.apInventory
        if inventory == nil or type(descriptor.race) ~= "string" then
            return false
        end
        inventory.crew = inventory.crew or {}
        inventory.crew[#inventory.crew + 1] = {
            race = descriptor.race, skill = descriptor.skill, display = descriptor.display,
        }
        if descriptor.isReplay or descriptor.noDelivery or not _G.apRecruitCrew then
            if descriptor.noDelivery and not descriptor.isReplay and _G.apNotifyStatus then
                _G.apNotifyStatus(apT("crew.received.menu",
                    { name = tostring(descriptor.display or descriptor.race) }))
            end
            return true
        end
        local aboard, reason = _G.apRecruitCrew(descriptor.race, descriptor.skill)
        fillerLog("crew member " .. tostring(descriptor.display or descriptor.race)
            .. (aboard and " aboard" or (" catalog only: " .. tostring(reason))))
        local waiting = not aboard and reason == "crew full" and _G.apOweCrew ~= nil
        if waiting then
            apOweCrew(descriptor.race, descriptor.skill)
        end
        if _G.apNotifyStatus then
            local key = aboard and "crew.received.aboard" or (waiting and "crew.waiting" or "crew.received.menu")
            _G.apNotifyStatus(apT(key, { name = tostring(descriptor.display or descriptor.race) }))
        end
        return true
    end

    if descriptor.kind == "shop" then
        if _G.apApplyShopItem == nil then
            fillerLog("shop.lua missing: shop item ignored")
            return false
        end
        return _G.apApplyShopItem(descriptor)
    end

    if descriptor.kind == "trap" then
        if TRAP_DELIVERY[descriptor.eff] == nil then
            fillerLog("unknown trap: " .. tostring(descriptor.eff))
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("item.unknown",
                    { name = descriptor.display or tostring(descriptor.eff) }))
            end
            return false
        end
        -- A burst (a release, a collect, traps received while out of a run) would spring them all at once and
        -- end the run: one trap, then a breather before the next.
        local fightTrap = IS_FIGHT_TRAP[descriptor.eff] == true
        if trapGapTicks > 0 and not fightTrap then
            if not deferredLogged.trap then
                deferredLogged.trap = true
                fillerLog("trap waits a few seconds after the previous one")
            end
            return false, "retry"
        end
        deferredLogged.trap = nil
        -- Only a burst is spaced: a lone trap springs at once, and so does the last one of a burst.
        local others = 0
        for _, waiting in ipairs(pending) do
            if waiting.kind == "trap" and waiting ~= descriptor and not IS_FIGHT_TRAP[waiting.eff] then
                others = others + 1
            end
        end
        if others > 0 and not fightTrap then
            trapGapTicks = TRAP_GAP_TICKS
        end
        local key, params = springTrap(player, descriptor.eff)
        if key == nil then
            fillerLog("trap fizzled: all floors already reached")
            if _G.apNotifyTrap then
                _G.apNotifyTrap(apT("trap.fizzled"))
            end
            return true
        end
        fillerLog("trap triggered: " .. key)
        if _G.apNotifyTrap then
            local effect = apT(key, params)
            -- Our own traps are named in the player's language; one from Trap Link keeps its game's name.
            local title = descriptor.display
            if not descriptor.fromLink and TRAP_TITLES[descriptor.eff] then
                title = apT(TRAP_TITLES[descriptor.eff])
            end
            if title ~= nil and title ~= "" then
                _G.apNotifyTrap(apT("trap.named", { name = title, effect = effect }), true)
            else
                _G.apNotifyTrap(effect)
            end
        end
        if _G.apTrapLinkOnTrap then
            apTry(TAG, _G.apTrapLinkOnTrap, descriptor)
        end
        return true
    end

    return false
end

-- New Crew Member items waiting in the queue for a free seat.
function apFillerCrewWaiting()
    local count = 0
    for _, descriptor in ipairs(pending) do
        if descriptor.kind == "filler" and descriptor.res == "crew" then
            count = count + (tonumber(descriptor.n) or 1)
        end
    end
    return count
end

-- Whether a delivery pass can hand things out now (in a run that counts, no fight).
function apFillerCanDeliver()
    return safeToDeliver() and apFillerRunCounts()
end

-- Weapons and drones still waiting, for the "wait for the next jump" line.
function apFillerEquipmentWaiting()
    local count = 0
    for _, descriptor in ipairs(pending) do
        local family = descriptor.kind
        if family == "shop" and descriptor.bp and _G.apBlueprintFamily then
            family = apBlueprintFamily(descriptor.bp)
        end
        if family == "weapon" or family == "drone" then
            count = count + 1
        end
    end
    return count
end

-- The weapons, drones and augments still waiting to come aboard, with why, for the Journal's waiting list.
-- reason: "cargo" (slots and cargo hold full), "store" (last cargo slot kept free at a store), "augment" (no free
-- augment slot), "jump" (they come aboard as the ship arrives at a beacon).
local WAIT_REASONS = { ["weapon slots and cargo full"] = "cargo", ["last cargo slot kept free at a store"] = "store",
                       ["no free augment slot"] = "augment" }
function apFillerWaitingItems()
    local list = {}
    local fighting = false
    pcall(function()
        local enemy = Hyperspace.ships.enemy
        fighting = Hyperspace.App.world.bStartedGame and enemy ~= nil and enemy._targetable.hostile ~= false
            and not enemy.bDestroyed
    end)
    for _, descriptor in ipairs(pending) do
        local family = descriptor.kind
        if family == "shop" and descriptor.bp and _G.apBlueprintFamily then
            family = apBlueprintFamily(descriptor.bp)
        end
        if (family == "weapon" or family == "drone" or family == "augment") and descriptor.bp then
            local label = descriptor.display or descriptor.bp
            if _G.apBlueprintLabel then label = apBlueprintLabel(descriptor.bp, descriptor.display) end
            -- Held back by nothing yet but a fight: they come once it is over, at this beacon.
            local reason = WAIT_REASONS[descriptor.waiting] or (fighting and "fight") or "jump"
            list[#list + 1] = { bp = descriptor.bp, label = label, reason = reason }
        end
    end
    return list
end

-- A run started without this seed does not count: what it would use up waits for a run that does.
local function runCounts()
    local contract = _G.apContractState
    if _G.apRunMatchesSeed == nil or noRunStarted() or contract == nil or contract.connected ~= true then
        return true
    end
    return apRunMatchesSeed()
end

function apFillerRunCounts()
    return runCounts()
end

-- Said once per run: a run continued at the Multiverse start beacon keeps its items until the first jump.
local toldWaitJump = false

local function tellWaitJump()
    if toldWaitJump or not startWipeDue() or not _G.apNotifyStatus then
        return
    end
    local ok, started = pcall(function() return Hyperspace.App.world.bStartedGame end)
    if ok and started then
        toldWaitJump = true
        apNotifyStatus(apT("item.wait_first_jump", { n = #pending }))
    end
end

function apDeliverPending()
    if #pending == 0 then
        return
    end
    for _, descriptor in ipairs(pending) do descriptor.tried = true end
    tellWaitJump()
    local counts = runCounts()
    local inRun = safeToDeliver() and counts
    local runOver = _G.apRunOver ~= nil and apRunOver()
    if not inRun and counts and not noRunStarted() and not runOver and _G.apShopKeepOwed then
        for _, descriptor in ipairs(pending) do
            if descriptor.kind == "shop" and not descriptor.isReplay and not descriptor.keptOwed then
                descriptor.keptOwed = true
                apShopKeepOwed(descriptor.bp)
            end
        end
    end
    local deliverable = function(descriptor)
        if inRun or SHIPLESS_KINDS[descriptor.kind] == true then
            return true
        end
        -- On an end screen (REJOUER comes next) as at the main menu: a weapon, drone or crew member opens the shop
        -- and the run start menu, it is not carried into the next run's cargo.
        if CATALOG_KINDS[descriptor.kind] and (noRunStarted() or not counts or runOver) then
            descriptor.noDelivery = true
            return true
        end
        return false
    end
    -- Runs every tick while something is queued: leave early when nothing can be delivered yet.
    if not inRun then
        local none = true
        for _, descriptor in ipairs(pending) do
            if deliverable(descriptor) then none = false break end
        end
        if none then
            return
        end
    end

    local delivered = 0
    local deferred = {}
    local index = 1
    while index <= #pending do
        local descriptor = pending[index]
        if not deliverable(descriptor) then
            index = index + 1
        else
            table.remove(pending, index)
            local ok, result, reason = pcall(deliverOne, descriptor)
            if ok and result then
                delivered = delivered + 1
                markProcessed(descriptor)
            elseif ok and reason == "retry" then
                deferred[#deferred + 1] = descriptor
            elseif ok then
                fillerLog("permanently dropped (" .. tostring(descriptor.kind) .. "): "
                    .. tostring(descriptor.display or descriptor.bp or descriptor.res or "?"))
                markProcessed(descriptor)
            else
                descriptor.attempts = (descriptor.attempts or 0) + 1
                fillerLog(string.format("delivery failed (%s%s, attempt %d): %s",
                    tostring(descriptor.kind),
                    descriptor.bp and (" " .. tostring(descriptor.bp)) or "",
                    descriptor.attempts, tostring(result)))
                if descriptor.attempts < 3 then
                    deferred[#deferred + 1] = descriptor
                else
                    markProcessed(descriptor)
                    if _G.apNotifyStatus then
                        _G.apNotifyStatus(apT("item.failed",
                            { name = descriptor.display or tostring(descriptor.kind) }))
                    end
                end
            end
        end
        inRun = safeToDeliver() and counts
    end
    for _, descriptor in ipairs(deferred) do
        pending[#pending + 1] = descriptor
    end

    if delivered > 0 then
        fillerLog(delivered .. " item(s) delivered, " .. #pending .. " pending")
    end
end

function apRunStartScrap()
    local percent = tonumber(_G.apSeedOption and apSeedOption("run_start_scrap") or 0) or 0
    local received = tonumber((_G.apInventory or {}).scrapReceived or 0) or 0
    return math.floor(received * percent / 100)
end

-- Given once the run is under way, not in on_init: the ship may not exist yet, the start events (Multiverse's)
-- come first, and the items of the seed may not all be in. The run's save says it is still owed.
local function giveRunStartScrap()
    if math.floor(tonumber(Hyperspace.playerVariables.ap_run_scrap_owed) or 0) ~= 1 then
        return
    end
    if not (_G.apInventorySynced and apInventorySynced()) then
        return
    end
    if Hyperspace.ships.player == nil or noRunStarted() or startWipeDue() then
        return
    end
    Hyperspace.playerVariables.ap_run_scrap_owed = 0
    local amount = apRunStartScrap()
    if amount <= 0 then
        return
    end
    Hyperspace.ships.player:ModifyScrapCount(amount, false)
    fillerLog("run start scrap: +" .. amount)
    if _G.apNotifyStatus then
        _G.apNotifyStatus(apT("filler.run_start_scrap", { n = amount }))
    end
end

script.on_init(function(newGame)
    if newGame then
        pcall(function() Hyperspace.playerVariables.ap_run_scrap_owed = 1 end)
    end
end)

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    apTry(TAG, giveRunStartScrap)
end)

function apFillerForgetSeed()
    local remaining = #pending
    pending = {}
    if remaining > 0 then
        fillerLog("new seed: " .. remaining .. " queued item(s) dropped")
    end
end

function apFillerResetForTesting()
    pending = {}
    trapGapTicks = 0
end

function apFillerPendingForTesting()
    return pending
end

function apFillerStatus()
    fillerLog(#pending .. " item(s) waiting to be delivered")
    for index, descriptor in ipairs(pending) do
        fillerLog(string.format("  %d. %s %s x%d", index, descriptor.kind,
            descriptor.res or descriptor.eff or "?", descriptor.n or 1))
    end
end

_G.apSupportedKinds = {
    ship = true, cap = true, start = true, filler = true, trap = true,
    weapon = true, drone = true, augment = true, shop = true, archive = true, crew = true, bundle = true,
    layout = true, progressive_ship = true, hat = true, pass = true,
    -- Not delivered as such: the seed says its first Progressive items unlock their system (inventory.lua).
    cap_unlock = true,
    -- Not an item either: the seed counts explored beacons (checks.lua).
    beacon_checks = true,
    -- Nor this one: the seed counts blue choices picked in events (checks.lua).
    blue_choices = true,
    -- Nor this: sector and Flagship checks shared by a cruiser's layouts (checks.lua).
    ship_progression = true,
    flagship = true,
    sabotage = true,
}

_G.apSupportedResources = {}
for name in pairs(RESOURCE_DELIVERY) do
    _G.apSupportedResources[name] = true
end

_G.apSupportedTrapEffects = {}
for name in pairs(TRAP_DELIVERY) do
    _G.apSupportedTrapEffects[name] = true
end

script.on_init(function()
    _G.apTrapFleetPushes = 0
    toldWaitJump = false
end)

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager.iShipId == 0 then
        apDeliverPending()
    end
end)

-- A fight trap comes as an event once the fight is on and no other event is open, one per fight. The Last Stand
-- keeps it for later, and so does a beacon that already has what the trap would bring.
local sprungHere = false
-- An anti-ship battery or a hazard brought by a trap goes away with the fight. Switching it off clears every
-- hazard, so the beacon's own ones (asteroids, sun, pulsar, ion storm) are put back right after.
local cleanupHere = nil

local RESTORE_EVENTS = {
    asteroid = "AP_TRAP_RESTORE_ASTEROID", sun = "AP_TRAP_RESTORE_SUN",
    pulsar = "AP_TRAP_RESTORE_PULSAR", storm = "AP_TRAP_RESTORE_STORM",
}
local HAZARD_EVENTS = {
    nebula = "AP_TRAP_HAZARD_NEBULA", storm = "AP_TRAP_HAZARD_STORM", asteroid = "AP_TRAP_HAZARD_ASTEROID",
    sun = "AP_TRAP_HAZARD_SUN", pulsar = "AP_TRAP_HAZARD_PULSAR",
}

-- What the beacon has on its own, before any trap.
local function beaconHazards()
    local hazards = {}
    pcall(function()
        local space = Hyperspace.App.world.space
        hazards.pds = space.bPDS == true or nil
        hazards.nebula = space.bNebula == true or nil
        hazards.storm = space.bStorm == true or nil
        hazards.asteroid = space.asteroidGenerator.bRunning == true or nil
        hazards.sun = space.sunLevel == true or nil
        hazards.pulsar = space.pulsarLevel == true or nil
    end)
    return hazards
end

-- Mind control and hacking, done by the mod for the enemy. One at a time, timed on the game's clock (a pause stops
-- it; not bAutoPaused, which stays up once an event box is closed: seen in game), and undone when the fight ends or the ship jumps. A mark in the run's save says one is under way: loaded
-- from a save made in the middle of it, the crew member and the system are given back at once.
local ENEMY_POWER = { mindSeconds = 15, hackSeconds = 8 }
local HACKABLE = { shields = true, engines = true, weapons = true, drones = true }
local activePower = nil

local function setPowerMark(on)
    pcall(function() Hyperspace.playerVariables.ap_trap_power_active = on and 1 or 0 end)
end

local function powerMarked()
    local ok, value = pcall(function() return Hyperspace.playerVariables.ap_trap_power_active end)
    return ok and tonumber(value) == 1
end

local function crewCanBeTaken(member)
    if member == nil or member.iShipId ~= 0 or member.currentShipId ~= 0 or member.bDead or member.bMindControlled then
        return false
    end
    local ok, immune = pcall(function()
        return member:OutOfGame() or member:IsDrone() or member:IsTelepathic()
    end)
    return ok and not immune
end

local function systemPower(system)
    local ok, power = pcall(function() return system:GetEffectivePower() end)
    if ok and tonumber(power) then
        return power
    end
    return system.powerState and system.powerState.first or 0
end

local function systemKey(system)
    local ok, name = pcall(function() return Hyperspace.ShipSystem.SystemIdToName(system.iSystemType) end)
    return ok and name or tostring(system.name)
end

local function holdHack(system)
    system.bUnderAttack = true
    system.iHackEffect = 2
end

local function releaseHack(system)
    system.iHackEffect = 0
    system.bUnderAttack = false
end

local ENEMY_POWER_START = {
    -- Never the last crew member able to answer: someone must be left to deal with them.
    mind_control = function(player)
        local candidates = {}
        local crew = player.vCrewList
        for i = 0, crew:size() - 1 do
            if crewCanBeTaken(crew[i]) then
                candidates[#candidates + 1] = crew[i]
            end
        end
        if #candidates < 2 then
            return false
        end
        local member = candidates[math.random(1, #candidates)]
        member:SetMindControl(true)
        activePower = { kind = "mind_control", target = member, left = ENEMY_POWER.mindSeconds }
        return true
    end,
    hacking = function(player)
        local candidates = {}
        local systems = player.vSystemList
        for i = 0, systems:size() - 1 do
            local system = systems[i]
            if system ~= nil and HACKABLE[systemKey(system)] and systemPower(system) > 0
                and (tonumber(system.iHackEffect) or 0) <= 0 then
                candidates[#candidates + 1] = system
            end
        end
        if #candidates == 0 then
            return false
        end
        local system = candidates[math.random(1, #candidates)]
        holdHack(system)
        activePower = { kind = "hacking", target = system, left = ENEMY_POWER.hackSeconds }
        return true
    end,
}

local function endEnemyPower(why)
    local power = activePower
    activePower = nil
    setPowerMark(false)
    if power == nil then
        return
    end
    pcall(function()
        if power.kind == "mind_control" then
            if power.target.bMindControlled then
                power.target:SetMindControl(false)
            end
        else
            releaseHack(power.target)
        end
    end)
    fillerLog("enemy " .. power.kind .. " over: " .. why)
end

-- Loaded from a save made while the enemy held a crew member or a system: nothing counts down any more.
local function releaseLeftovers()
    local player = Hyperspace.ships.player
    if player == nil then
        return
    end
    local crew = player.vCrewList
    for i = 0, crew:size() - 1 do
        local member = crew[i]
        if member ~= nil and member.iShipId == 0 and not member.bDead and member.bMindControlled then
            pcall(function() member:SetMindControl(false) end)
        end
    end
    local systems = player.vSystemList
    for i = 0, systems:size() - 1 do
        local system = systems[i]
        if system ~= nil and HACKABLE[systemKey(system)] and (tonumber(system.iHackEffect) or 0) > 0 then
            pcall(releaseHack, system)
        end
    end
    setPowerMark(false)
    fillerLog("enemy power from before the load given back")
end

local function gamePaused()
    local ok, paused = pcall(function()
        local gui = Hyperspace.App.gui
        return gui.bPaused or gui.menu_pause or gui.event_pause or gui.choiceBoxOpen
    end)
    return not ok or paused == true
end

local function frameSeconds()
    local ok, factor = pcall(function() return Hyperspace.FPS.SpeedFactor end)
    factor = ok and tonumber(factor) or nil
    return (factor and factor > 0) and math.min(factor * 0.0625, 0.25) or 1 / 60
end

local fightOver

local function tickEnemyPower()
    if activePower == nil then
        if powerMarked() then
            releaseLeftovers()
        end
        return
    end
    local ok, over = pcall(fightOver)
    if ok and over then
        endEnemyPower("the fight is over")
        return
    end
    if activePower.kind == "mind_control" and (activePower.target.bDead or not activePower.target.bMindControlled) then
        endEnemyPower("the crew member is free or gone")
        return
    end
    if gamePaused() then
        return
    end
    activePower.left = activePower.left - frameSeconds()
    if activePower.left <= 0 then
        endEnemyPower("time is up")
        return
    end
    if activePower.kind == "hacking" then
        holdHack(activePower.target)
    end
end

function apEnemyPowerForTesting()
    return activePower
end

local function trapEvents(trap, hazards)
    if trap.start ~= nil and activePower ~= nil then
        return {}
    end
    if trap.name == "super_shield" then
        local ok, shielded = pcall(function() return Hyperspace.ships.enemy:HasSystem(0) end)
        if not (ok and shielded) then
            return {}
        end
    end
    if trap.name == "asb" then
        return not hazards.pds and trap.events or {}
    end
    if trap.name == "hazard" then
        local events = {}
        for _, hazard in ipairs({ "nebula", "storm", "asteroid", "sun", "pulsar" }) do
            if not hazards[hazard] then
                events[#events + 1] = HAZARD_EVENTS[hazard]
            end
        end
        return events
    end
    local ok, level = pcall(function() return Hyperspace.App.world.starMap.worldLevel end)
    if trap.early and ok and tonumber(level) and level + 1 <= EARLY_SECTORS then
        return trap.early
    end
    return trap.events
end

local function springFightTrap()
    if sprungHere then
        return
    end
    local ready = false
    pcall(function()
        local app = Hyperspace.App
        local gui = app.gui
        local enemy = Hyperspace.ships.enemy
        ready = app.world.bStartedGame and not (gui.choiceBoxOpen or gui.event_pause or gui.menu_pause)
            and enemy ~= nil and not enemy.bDestroyed and enemy._targetable.hostile == true
            and not app.world.starMap.bossLevel
    end)
    if not ready then
        return
    end
    local hazards = beaconHazards()
    for _, trap in ipairs(FIGHT_TRAPS) do
        local armed = apFightTrapArmed(trap.name)
        local events = trapEvents(trap, hazards)
        local started = true
        if armed > 0 and #events > 0 and trap.start ~= nil then
            local ok, result = pcall(ENEMY_POWER_START[trap.start], Hyperspace.ships.player)
            started = ok and result == true
            if not ok then
                fillerLog("fight trap " .. trap.name .. " not started: " .. tostring(result))
            end
        end
        if armed > 0 and #events > 0 and started then
            local event = events[math.random(1, #events)]
            local ok, err = pcall(function()
                Hyperspace.CustomEventsParser.GetInstance():LoadEvent(Hyperspace.App.world, event, false, -1)
            end)
            if not ok then
                fillerLog("fight trap " .. trap.name .. " not sprung: " .. tostring(err))
                endEnemyPower("its event did not load")
                return
            end
            if trap.start ~= nil then
                setPowerMark(true)
            end
            setFightTrapArmed(trap.name, armed - 1)
            sprungHere = true
            if trap.name == "asb" or trap.name == "hazard" then
                cleanupHere = { trap = trap.name, hazards = hazards,
                                nebulaAdded = event == HAZARD_EVENTS.nebula
                                    or (event == HAZARD_EVENTS.storm and not hazards.nebula) }
            end
            fillerLog("fight trap sprung: " .. event)
            return
        end
    end
end

-- A pact that turns on you strikes in the next fight, not at the quiet shop beacon where a fire or a breach is
-- repaired for free. Kept in the run's save, so quitting does not cancel it. At most two strike per fight.
local DEAL_EFFECTS = { "fire", "breach", "system_damage", "hull_damage", "fuel_leak" }
local DEAL_STRIKES_PER_FIGHT = 2
local dealStrikesHere = 0

function apDealBacklashArmed()
    local ok, value = pcall(function() return Hyperspace.playerVariables.ap_deal_backlash end)
    return ok and math.floor(tonumber(value) or 0) or 0
end

local function setDealBacklash(n)
    pcall(function() Hyperspace.playerVariables.ap_deal_backlash = math.max(0, n) end)
end

function apArmDealBacklash()
    setDealBacklash(apDealBacklashArmed() + 1)
    fillerLog("pact backlash armed for the next fight (" .. apDealBacklashArmed() .. " waiting)")
end

local function strikeDealBacklash()
    local armed = apDealBacklashArmed()
    if armed <= 0 or dealStrikesHere >= DEAL_STRIKES_PER_FIGHT then
        return
    end
    local ready = false
    pcall(function()
        local app = Hyperspace.App
        local gui = app.gui
        local enemy = Hyperspace.ships.enemy
        local player = Hyperspace.ships.player
        ready = app.world.bStartedGame and player ~= nil and not player.bDestroyed
            and not (gui.choiceBoxOpen or gui.event_pause or gui.menu_pause)
            and enemy ~= nil and not enemy.bDestroyed and enemy._targetable.hostile == true
    end)
    if not ready or not runCounts() then
        return
    end
    setDealBacklash(armed - 1)
    dealStrikesHere = dealStrikesHere + 1
    local key, params = springTrap(Hyperspace.ships.player, DEAL_EFFECTS[math.random(1, #DEAL_EFFECTS)])
    if key == nil then
        fillerLog("pact backlash fizzled: all floors already reached")
        return
    end
    fillerLog("pact backlash struck: " .. key)
    if _G.apNotifyTrap then
        _G.apNotifyTrap(apT("trap.named", { name = apT("deal.own_pact"), effect = apT(key, params) }), true)
    end
end

-- The enemy surrendered, fled or is beaten: what the trap brought goes, it was not part of the beacon.
fightOver = function()
    local enemy = Hyperspace.ships.enemy
    if enemy == nil or enemy.bDestroyed or enemy._targetable.hostile ~= true then
        return true
    end
    if enemy.ship.hullIntegrity.first <= 0 then
        return true
    end
    return not enemy.bAutomated and enemy:CountCrew(false) == 0
end

local function cleanUpTrap()
    if cleanupHere == nil then
        return
    end
    local ready = false
    pcall(function()
        local gui = Hyperspace.App.gui
        ready = not (gui.choiceBoxOpen or gui.event_pause or gui.menu_pause) and fightOver()
    end)
    if not ready then
        return
    end
    local cleanup = cleanupHere
    cleanupHere = nil
    local ending = "AP_TRAP_ASB_END"
    if cleanup.trap == "hazard" then
        ending = cleanup.nebulaAdded and "AP_TRAP_HAZARD_END_NEBULA" or "AP_TRAP_HAZARD_END"
    end
    local ok, err = pcall(function()
        local parser = Hyperspace.CustomEventsParser.GetInstance()
        parser:LoadEvent(Hyperspace.App.world, ending, false, -1)
        for _, hazard in ipairs({ "asteroid", "sun", "pulsar", "storm" }) do
            if cleanup.hazards[hazard] then
                parser:LoadEvent(Hyperspace.App.world, RESTORE_EVENTS[hazard], false, -1)
            end
        end
    end)
    fillerLog(ok and ("trap " .. cleanup.trap .. " cleared: the fight is over")
        or ("trap not cleared: " .. tostring(err)))
end

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager.iShipId == 0 then
        if activePower ~= nil then
            endEnemyPower("the ship jumped")
        end
        sprungHere = false
        cleanupHere = nil
        dealStrikesHere = 0
    end
end)

script.on_init(function()
    activePower = nil
    sprungHere = false
    cleanupHere = nil
    dealStrikesHere = 0
end)

local pollDivider = 0
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    if trapGapTicks > 0 then
        trapGapTicks = trapGapTicks - 1
    end
    apTry(TAG, tickEnemyPower)
    pollDivider = (pollDivider + 1) % 120
    if pollDivider == 0 then
        apDeliverPending()
    end
    if pollDivider % 30 == 0 then
        apTry(TAG, springFightTrap)
        apTry(TAG, cleanUpTrap)
        apTry(TAG, strikeDealBacklash)
    end
end)

fillerLog("filler and traps module loaded (console: LUA apFillerStatus())")

-- The Magic Hat's events read run variables: ap_hat_on shows the hat in the reroute menu, ap_hat_<menu> each of
-- its three menus, ap_hat_<key> each destination received.
local function hatMenu(key)
    if key:find("_secret$") then return "secret" end
    if key:find("_unique$") or key == "stargrove" then return "unique" end
    return "generic"
end

function apSyncMagicHat()
    local received = ((_G.apInventory or {}).hat) or {}
    local menus, any = {}, false
    for key in pairs(received) do
        Hyperspace.playerVariables["ap_hat_" .. key] = 1
        menus[hatMenu(key)] = true
        any = true
    end
    for _, menu in ipairs({ "generic", "unique", "secret" }) do
        Hyperspace.playerVariables["ap_hat_" .. menu] = menus[menu] and 1 or 0
    end
    Hyperspace.playerVariables.ap_hat_on = any and 1 or 0
end

local hatDivider = 0
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    hatDivider = (hatDivider + 1) % 30
    if hatDivider == 0 then
        apTry(TAG, apSyncMagicHat)
    end
end)
