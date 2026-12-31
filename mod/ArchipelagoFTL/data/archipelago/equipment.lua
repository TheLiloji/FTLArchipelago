local TAG = "[AP-equip] "

local function equipLog(message)
    log(TAG .. message)
end

function apBlueprintFamily(name)
    local blueprints = Hyperspace.Blueprints
    local getters = {
        weapon = "GetWeaponBlueprint",
        drone = "GetDroneBlueprint",
        augment = "GetAugmentBlueprint",
    }
    for family, getter in pairs(getters) do
        local ok, blueprint = pcall(function()
            return blueprints[getter](blueprints, name)
        end)
        if ok and blueprint ~= nil and tostring(blueprint.name) == name then
            return family
        end
    end
    return nil
end

-- With weapon slots and cargo full, FTL puts an item in the "over capacity" box, and Hyperspace keeps a list
-- of them. Going back to the main menu with a dozen there crashes the game. The box can't be read from Lua
-- (Hyperspace counts it as cargo), so at most a few weapons and drones arrive per beacon; the box empties at
-- each jump and the rest follow then.
local PER_BEACON = 4
local deliveredHere = 0

-- The box also empties at each jump, and what is in it is lost: with the slots and the cargo hold full, an
-- item waits for room instead.
local CARGO_SLOTS = 4
local CARGO_FULL = "weapon slots and cargo full"
local CARGO_KEPT = "last cargo slot kept free at a store"
local NEXT_JUMP = "waits for the next jump"
-- Weapons and drones only come aboard as the ship arrives at a beacon: coming in at any time, they would take
-- back each cargo slot the player frees to sell or buy. Right at a jump the game still points at the beacon
-- left behind, so the delivery is made on the next tick, once the new one is known.
local justArrived = false
local arrivalDue = false
local arrivalOpen = false

-- A store sells an Archipelago package as a weapon, so buying one takes a cargo slot: there, the last free cargo
-- slot is kept for buying, and what would take it waits until the player leaves the store.
local function atAStore()
    return _G.apAtAStore ~= nil and apAtAStore()
end

local noRoom

-- The start-of-run menu: whether a weapon or a drone has a place aboard right now (slot or cargo).
function apEquipmentHasRoom(family)
    local ok, why = pcall(noRoom, family)
    return not ok or why == nil
end

-- nil when the item fits, else why it waits.
noRoom = function(family)
    local ok, why = pcall(function()
        local player = Hyperspace.ships.player
        local system = family == "weapon" and player.weaponSystem or player.droneSystem
        if system ~= nil then
            local held = family == "weapon" and system.weapons or system.drones
            if held:size() < system.slot_count then
                return nil
            end
        end
        local held = Hyperspace.App.gui.equipScreen:GetCargoHold():size()
        if held >= CARGO_SLOTS then
            return CARGO_FULL
        end
        if held == CARGO_SLOTS - 1 and atAStore() then
            return CARGO_KEPT
        end
        return nil
    end)
    return ok and why or nil
end

local function deliverEquipped(name, family, chosen)
    local equipment = Hyperspace.App.gui.equipScreen
    if equipment == nil then
        return nil, "equipment screen unavailable"
    end
    if not arrivalOpen and not chosen then
        return nil, NEXT_JUMP
    end
    if deliveredHere >= PER_BEACON and not chosen then
        return nil, "enough equipment for this beacon"
    end
    local why = noRoom(family)
    if why ~= nil then
        return nil, why
    end
    local blueprints = Hyperspace.Blueprints
    if family == "weapon" then
        equipment:AddWeapon(blueprints:GetWeaponBlueprint(name), true, false)
    else
        equipment:AddDrone(blueprints:GetDroneBlueprint(name), true, false)
    end
    deliveredHere = deliveredHere + 1
    return name
end

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager ~= nil and shipManager.iShipId == 0 then
        deliveredHere = 0
        justArrived = true
        arrivalDue = true
    end
end)

-- Held back by a fight, the arrival delivery waits for it to end, still at this beacon.
local function deliverOnArrival()
    if not (_G.apFillerCanDeliver and apFillerCanDeliver() and _G.apDeliverPending) then
        return
    end
    arrivalDue = false
    arrivalOpen = true
    pcall(apDeliverPending)
    arrivalOpen = false
    local waiting = _G.apFillerEquipmentWaiting and apFillerEquipmentWaiting() or 0
    if waiting > 0 then
        equipLog(waiting .. " weapon(s) or drone(s) wait for the next jump")
    end
end

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    if justArrived then
        justArrived = false
        return
    end
    if arrivalDue then
        deliverOnArrival()
    end
end)

script.on_init(function()
    deliveredHere = 0
    arrivalDue = true
end)

local AUGMENT_SLOTS = 3

-- FTL holds three augments: with all three taken, the new one waits for a free slot instead of vanishing.
local function augmentsAboard(player)
    local ok, count = pcall(function()
        local list = player:GetAugmentationList()
        local n = 0
        for i = 0, list:size() - 1 do
            if tostring(list[i]):sub(1, 3) ~= "AP_" then n = n + 1 end
        end
        return n
    end)
    return ok and count or 0
end

local function deliverAugment(name)
    local player = Hyperspace.ships.player
    if player == nil then
        return nil, "no ship"
    end
    if augmentsAboard(player) >= AUGMENT_SLOTS then
        return nil, "no free augment slot"
    end
    player:AddAugmentation(name)
    return name
end

-- How many copies of a weapon, drone or augment the ship holds: slots, cargo, augments and drones.
function apShipCount(name)
    local count = 0
    local function countIn(getList)
        local ok, list = pcall(getList)
        if not ok or list == nil then
            return
        end
        for i = 0, list:size() - 1 do
            local held = list[i]
            local okName, heldName = pcall(function()
                return type(held) == "string" and held or held.blueprint.name
            end)
            if okName and tostring(heldName) == name then
                count = count + 1
            end
        end
    end
    local player = Hyperspace.ships.player
    if player == nil then
        return 0
    end
    countIn(function() return player.weaponSystem and player.weaponSystem.weapons end)
    countIn(function() return player.droneSystem and player.droneSystem.drones end)
    countIn(function() return Hyperspace.App.gui.equipScreen:GetCargoHold() end)
    countIn(function() return player:GetAugmentationList() end)
    return count
end

function apDeliverEquipment(descriptor)
    local queued = descriptor
    local name = descriptor.bp
    if name == nil or name == "" then
        equipLog("descriptor without a blueprint, ignored")
        return false
    end
    if descriptor.owed and _G.apShopOwedAlreadyAboard and apShopOwedAlreadyAboard(name) then
        return true
    end

    local family = apBlueprintFamily(name)
    if family == nil then
        equipLog("unknown blueprint, item NOT delivered: " .. tostring(name)
            .. " (kind " .. tostring(descriptor.kind) .. ")")
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("item.unknown",
                { name = descriptor.display or tostring(name) }))
        end
        return false
    end
    if family ~= descriptor.kind then
        equipLog(string.format("kind corrected for %s: %s -> %s", name, descriptor.kind, family))
        queued.kind = family
        descriptor = { kind = family, bp = name, display = descriptor.display,
            sender = descriptor.sender, silent = descriptor.silent }
    end

    local delivered, err
    if descriptor.kind == "weapon" or descriptor.kind == "drone" then
        delivered, err = deliverEquipped(name, descriptor.kind, descriptor.chosen)
    elseif descriptor.kind == "augment" then
        delivered, err = deliverAugment(name)
    else
        return false
    end

    if delivered == nil then
        -- Between two beacons every try says "next jump": the reason found at the last arrival (cargo full, the
        -- slot kept for the store) stays the one the Journal shows.
        if err == NEXT_JUMP and queued.waiting ~= nil then
            return false, "retry"
        end
        -- Retried every few seconds until it fits: say it once per reason, not at each try.
        if queued.waiting ~= err then
            queued.waiting = err
            equipLog("delivery deferred for " .. tostring(name) .. ": " .. tostring(err))
            local label = descriptor.display or (_G.apHumaniseId and _G.apHumaniseId(name)) or name
            -- Said once per item, however often the reason changes: the Journal of the TAB lists what waits and why.
            -- Waiting for the next beacon is the usual way in, worth no line of its own: only what is held back is.
            if _G.apNotifyWaiting and err ~= NEXT_JUMP and err ~= "enough equipment for this beacon" then
                _G.apNotifyWaiting(label)
            end
        end
        return false, "retry"
    end

    local label = descriptor.display or (_G.apHumaniseId and _G.apHumaniseId(name)) or tostring(name)
    equipLog("delivered: " .. name .. " (" .. descriptor.kind .. ")")
    if not descriptor.chosen and _G.apShopCopyAboard then
        apShopCopyAboard(name)
    end
    if queued.aboardNotice and _G.apNotifyStatus then
        -- The copy of an item received earlier, put aboard now: said plainly, it is not a new item.
        _G.apNotifyStatus(apT("item.aboard", { item = label }))
    elseif _G.apNotifyItem and not descriptor.silent then
        _G.apNotifyItem(label, descriptor.sender)
    end
    return true
end

local SKILLS = { pilot = 0, engines = 1, shields = 2, weapons = 3, repair = 4, combat = 5 }

-- The seed names races as the base game does; a mod can call one differently. FTL gives a human for a race it does
-- not know, without a word.
function apRaceInGame(race)
    return (_G.apRaceNames or {})[race] or race
end

function apRecruitCrew(race, skill)
    local player = Hyperspace.ships.player
    if player == nil then
        return false, "no ship"
    end
    local isFullOk, isFull = pcall(function() return player:IsCrewFull() end)
    if isFullOk and isFull then
        return false, "crew full"
    end
    local ok, member = pcall(function()
        return player:AddCrewMemberFromString("", apRaceInGame(race), false, 0, false, math.random(0, 1) == 0)
    end)
    if not ok or member == nil then
        return false, "recruit failed"
    end
    local number = SKILLS[skill or ""]
    if number ~= nil then
        pcall(function() member:MasterSkill(number) end)
    end
    equipLog("recruit: " .. tostring(race) .. (skill and (" expert in " .. skill) or ""))
    return true
end

-- A crew member received with the crew full waits for a free seat instead of being lost: counted per race and
-- skill in the run's save, and brought aboard as soon as someone leaves the crew.
local function owedVariable(race, skill)
    return "ap_crew_owed_" .. tostring(race) .. (skill and ("_" .. tostring(skill)) or "")
end

local function owedCount(race, skill)
    local ok, value = pcall(function() return Hyperspace.playerVariables[owedVariable(race, skill)] end)
    return ok and math.floor(tonumber(value) or 0) or 0
end

local function setOwed(race, skill, n)
    pcall(function() Hyperspace.playerVariables[owedVariable(race, skill)] = n end)
end

function apOweCrew(race, skill)
    setOwed(race, skill, owedCount(race, skill) + 1)
    equipLog("crew full: " .. tostring(race) .. " waits for a free seat")
end

-- Only races Archipelago gave can be owed: the inventory lists them.
local function owedCrew()
    local list, seen = {}, {}
    local function add(race, skill)
        local variable = owedVariable(race, skill)
        if not seen[variable] and owedCount(race, skill) > 0 then
            seen[variable] = true
            list[#list + 1] = { race = race, skill = skill }
        end
    end
    local inventory = _G.apInventory or {}
    for race in pairs(inventory.crewProgress or {}) do
        add(race, nil)
    end
    for _, entry in ipairs(inventory.crew or {}) do
        add(entry.race, entry.skill)
        add(entry.race, nil)
    end
    return list
end

function apOwedCrewCount()
    local count = _G.apFillerCrewWaiting and apFillerCrewWaiting() or 0
    for _, entry in ipairs(owedCrew()) do
        count = count + owedCount(entry.race, entry.skill)
    end
    return count
end

function apSeatOwedCrew()
    local player = Hyperspace.ships.player
    if player == nil then
        return 0
    end
    local seated = 0
    for _, entry in ipairs(owedCrew()) do
        while owedCount(entry.race, entry.skill) > 0 do
            if not apRecruitCrew(entry.race, entry.skill) then
                return seated
            end
            setOwed(entry.race, entry.skill, owedCount(entry.race, entry.skill) - 1)
            seated = seated + 1
            local name = _G.apRaceLabel and apRaceLabel(entry.race) or entry.race
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("crew.seated", { name = tostring(name) }))
            end
        end
    end
    return seated
end

local seatTicks = 0
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    seatTicks = seatTicks + 1
    if seatTicks < 60 then
        return
    end
    seatTicks = 0
    if _G.apFillerCanDeliver and apFillerCanDeliver() then
        apTry("[AP-equip] ", apSeatOwedCrew)
    end
end)

function apCargoStatus()
    pcall(function()
        local equipment = Hyperspace.App.gui.equipScreen
        if equipment == nil then
            equipLog("equipment screen unavailable (out of run?)")
            return
        end
        local cargo = equipment:GetCargoHold()
        equipLog("cargo: " .. cargo:size() .. " item(s)")
        for i = 0, cargo:size() - 1 do
            equipLog("  " .. tostring(cargo[i]))
        end
    end)
end

equipLog("equipment module loaded (console: LUA apCargoStatus())")
