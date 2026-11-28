local TAG = "[AP-crewnames] "

local function namesLog(message)
    log(TAG .. message)
end

-- crew_names: a crew member who joins during a run takes the name of another player of the multiworld, then
-- (multiworld_and_team) of someone who made or tested the mod. Once every name is aboard, FTL's own stay.
local TEAM = { "Liloji", "Trapper", "Eto", "File Missing", "Yunus", "Rhythm", "Duck", "Fletchy", "Mongolico",
               "Studkid", "Simba", "Astron" }

local config = { mode = "vanilla", players = {}, slots = {}, labels = {} }
local freshRun = false
local renameLocked = false
local unsupportedReported = false

-- FTL's fonts only draw plain ASCII: a slot name with anything else would show holes.
local function drawable(name)
    return type(name) == "string" and name:match("^[ -~]+$") ~= nil and name:match("%S") ~= nil
end

function apCrewNamesConfigure(mode, players, roster)
    config.mode = (mode == "multiworld" or mode == "multiworld_and_team") and mode or "vanilla"
    config.players = {}
    for _, name in ipairs(type(players) == "table" and players or {}) do
        if drawable(name) then
            config.players[#config.players + 1] = name
        end
    end
    config.slots = {}
    config.labels = {}
    local used = {}
    for _, entry in ipairs(type(roster) == "table" and roster or {}) do
        if type(entry) == "table" and type(entry.slot) == "number" and entry.slot > 0
            and entry.slot % 1 == 0 and drawable(entry.name) and not used[entry.name]
            and config.labels[entry.slot] == nil then
            local label = "*" .. entry.name
            used[entry.name] = true
            config.slots[#config.slots + 1] = entry.slot
            config.labels[entry.slot] = label
        end
    end
    unsupportedReported = false
    namesLog(string.format("mode %s, %d player name(s)", config.mode, #config.players))
end

function apCrewNamesPool()
    local pool = {}
    if config.mode == "vanilla" then
        return pool
    end
    for _, name in ipairs(config.players) do
        pool[#pool + 1] = name
    end
    if config.mode == "multiworld_and_team" then
        for _, name in ipairs(TEAM) do
            pool[#pool + 1] = name
        end
    end
    return pool
end

local function memberIs(member, method)
    local ok, result = pcall(function() return member[method](member) end)
    return ok and result == true
end

-- Holograms, projections, pets and other crew without a crew slot keep FTL's name: see deathlink.lua.
local function temporary(member)
    local ok, result = pcall(function()
        local extend = member.extend
        return extend.deathTimer ~= nil or extend.noSlot == true
    end)
    return ok and result == true
end

local function crewKey(member)
    local ok, id = pcall(function() return member.extend.selfId end)
    if ok and id ~= nil and id >= 0 then
        return "id" .. tostring(id)
    end
    return "name:" .. tostring(member:GetName())
end

local function runInProgress()
    local ok, started = pcall(function()
        local app = Hyperspace.App
        return app.world.bStartedGame == true and app.menu.shipBuilder.bOpen ~= true
    end)
    return ok and started == true
end

-- Our own crew aboard, alive: what gets a name.
local function ownCrew()
    local crew = {}
    local list = Hyperspace.ships.player.vCrewList
    for i = 0, list:size() - 1 do
        local member = list[i]
        if member ~= nil and member.iShipId == 0 and not member.bDead and not memberIs(member, "IsDrone")
            and not temporary(member) then
            crew[#crew + 1] = member
        end
    end
    return crew
end

local function rename(member, name)
    local ok, err = pcall(function()
        local text = Hyperspace.TextString()
        text.data = name
        text.isLiteral = true
        member:SetName(text, true)
    end)
    if not ok then
        namesLog("rename failed: " .. tostring(err))
    end
    return ok
end

-- Hyperspace saves the crew ID and the integer run variables with the same continue file.
local function linkKey(member)
    local ok, id = pcall(function() return member.extend.selfId end)
    if ok and type(id) == "number" and id >= 0 then
        return "ap_crew_link_" .. tostring(id) .. (_G.apSlotSuffix and apSlotSuffix() or "")
    end
end

function apCrewLinkSlot(member)
    local key = linkKey(member)
    if key == nil then return nil end
    local variables = Hyperspace.playerVariables
    local seed = _G.apSeedFingerprint and apSeedFingerprint() or 0
    if seed == 0 or variables.ap_crew_link_seed ~= seed then return nil end
    local slot = variables[key]
    if config.labels[slot] == tostring(member:GetName()) then return slot end
end

function apCrewLinkWasIncoming(member)
    local key = linkKey(member)
    return key ~= nil and Hyperspace.playerVariables[key .. "_incoming"] == 1
end

function apCrewLinkMarkIncoming(member)
    local key = linkKey(member)
    if key then Hyperspace.playerVariables[key .. "_incoming"] = 1 end
end

local function setRenameLock(wanted)
    if wanted ~= renameLocked and _G.apNetCrewRenameLock then
        if apNetCrewRenameLock(wanted) then renameLocked = wanted end
    end
end

local function sampleLinks()
    setRenameLock(true)
    if not renameLocked then return end
    local variables = Hyperspace.playerVariables
    local seed = _G.apSeedFingerprint and apSeedFingerprint() or 0
    if seed == 0 then return end
    if variables.ap_crew_link_seed ~= 0 and variables.ap_crew_link_seed ~= nil
        and variables.ap_crew_link_seed ~= seed then return end
    local initialize = variables.ap_crew_link_seed ~= seed
    variables.ap_crew_link_seed = seed

    local crew, occupied, seen = {}, {}, {}
    local function visit(list, canAssign)
        for i = 0, list:size() - 1 do
            local member = list[i]
            if member and member.iShipId == 0 and not memberIs(member, "IsDrone") and not temporary(member) then
                local key = linkKey(member)
                if key and not seen[key] and (not canAssign or not member.bDead) then
                    seen[key] = true
                    local slot = apCrewLinkSlot(member)
                    if slot then occupied[slot] = true end
                    if canAssign and not member.bDead then crew[#crew + 1] = { key, member } end
                end
            end
        end
    end
    visit(Hyperspace.ships.player.vCrewList, true)
    if Hyperspace.ships.enemy then visit(Hyperspace.ships.enemy.vCrewList, true) end
    local ok, queued = pcall(function() return Hyperspace.CrewFactory:GetCloneReadyList(true) end)
    if ok and queued then visit(queued, false) end
    local death = _G.apDeathLinkState
    for _, waiting in pairs(death.cloning) do
        if waiting.slot then occupied[waiting.slot] = true end
    end
    for _, waiting in pairs(death.away) do
        if waiting.last.slot then occupied[waiting.last.slot] = true end
    end

    for _, pair in ipairs(crew) do
        local key, member = pair[1], pair[2]
        local incomingKey = key .. "_incoming"
        if variables[incomingKey] == 1 and tonumber(member.health.first) > 0 then
            variables[incomingKey] = 0
        end
        local previous = variables[key]
        if previous == nil or previous == 0 then
            variables[key] = -1
            if not initialize or freshRun then
                for _, slot in ipairs(config.slots) do
                    if not occupied[slot] and rename(member, config.labels[slot]) then
                        variables[key] = slot
                        occupied[slot] = true
                        break
                    end
                end
            end
        end
    end
    freshRun = false
    if not unsupportedReported and _G.apNetConnected and apNetConnected()
        and _G.apNetTargetedDeathSupported and not apNetTargetedDeathSupported() then
        unsupportedReported = true
        namesLog("targeted crew DeathLink requires a compatible client and Archipelago server 0.6.8")
        if _G.apNotifyStatus then apNotifyStatus(apT("deathlink.not_sent")) end
    end
end

-- The crew aboard when a run starts or is continued is known: only those who join later get a new name.
local known = nil

local function sample()
    if not runInProgress() or Hyperspace.ships.player == nil then
        known = nil
        setRenameLock(false)
        return
    end
    if _G.apDeathLinkTargetsCrew and apDeathLinkTargetsCrew() then
        sampleLinks()
        return
    end
    setRenameLock(false)
    local crew = ownCrew()
    if known == nil then
        known = {}
        for _, member in ipairs(crew) do
            known[crewKey(member)] = true
        end
        return
    end
    local pool = apCrewNamesPool()
    for _, member in ipairs(crew) do
        local key = crewKey(member)
        if not known[key] then
            known[key] = true
            if #pool > 0 then
                local used = {}
                for _, other in ipairs(crew) do
                    used[tostring(other:GetName())] = true
                end
                for _, name in ipairs(pool) do
                    if not used[name] then
                        local before = tostring(member:GetName())
                        if rename(member, name) then
                            namesLog(before .. " joins as " .. name)
                        end
                        break
                    end
                end
            end
        end
    end
end

local divider = 0
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    divider = (divider + 1) % 30
    if divider == 0 then
        apTry(TAG, sample)
    end
end)

script.on_init(function(newGame)
    known = nil
    freshRun = newGame == true
    setRenameLock(_G.apDeathLinkTargetsCrew and apDeathLinkTargetsCrew() or false)
end)

script.on_internal_event(Defines.InternalEvents.MAIN_MENU, function()
    known = nil
    setRenameLock(false)
end)

namesLog("crew names module loaded")
