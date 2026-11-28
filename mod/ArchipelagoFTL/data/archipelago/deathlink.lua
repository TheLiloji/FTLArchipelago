local TAG = "[AP-death] "

local function deathLog(message)
    log(TAG .. message)
end

local TICKS_PER_SECOND = 60

_G.apDeathLink = {
    enabled = false,
    offered = false,
    toggle = true,
    trigger = "both",
    effect = "major_incident",
    cloned = false,
    graceSeconds = 15,
}

_G.apDeathLinkTriggers = { ship_destroyed = true, crew_death = true, both = true, crew_link = true, crew_link_both = true }
_G.apDeathLinkEffects = {
    major_incident = true, crew_member = true, hull_damage = true, fire = true,
    boarding = true, varied = true,
}

local state = {
    ticks = 0,
    lastReceivedAt = nil,
    lastSentAt = nil,
    sent = 0,
    received = 0,
    ignored = 0,
    knownCrew = nil,
    dying = {},
    cloning = {},
    away = {},
    applying = false,
    pendingTargets = {},
    lastTargetedAt = {},
    runLost = false,
}

_G.apDeathLinkState = state

local function mutedKey()
    return apNetSlotKey("ap_deathlink_off_" .. tostring(_G.apSeedFingerprint and apSeedFingerprint() or 0))
end

function apDeathLinkRemembered()
    return _G.apNetRecallText ~= nil and apNetRecallText(mutedKey()) == "1"
end

-- The player's own choice for this slot, from the dashboard. The seed's death_link_toggle can forbid it.
function apDeathLinkToggle()
    local config = _G.apDeathLink
    if not config.offered or config.toggle == false then
        return false
    end
    config.enabled = not config.enabled
    if _G.apNetRememberText then
        apNetRememberText(mutedKey(), config.enabled and "" or "1")
    end
    state.knownCrew = nil
    state.pendingTargets = {}
    state.cloning = {}
    state.away = {}
    if _G.apNetAnnounceTags then
        apNetAnnounceTags()
    end
    deathLog("toggled from the dashboard: " .. (config.enabled and "on" or "off"))
    if _G.apNotifyStatus then
        _G.apNotifyStatus(apT(config.enabled and "deathlink.turned_on" or "deathlink.turned_off"))
    end
    return true
end

function apDeathLinkConfigure(settings)
    if type(settings) ~= "table" then
        return false
    end
    local config = _G.apDeathLink
    for _, key in ipairs({ "enabled", "toggle", "trigger", "effect", "cloned", "graceSeconds" }) do
        if settings[key] ~= nil then
            config[key] = settings[key]
        end
    end
    config.offered = config.enabled == true
    state.pendingTargets = {}
    if config.offered and config.toggle ~= false and apDeathLinkRemembered() then
        config.enabled = false
    end
    deathLog(string.format("configure: enabled=%s trigger=%s effect=%s cloned=%s grace=%ss",
        tostring(config.enabled), config.trigger, config.effect, tostring(config.cloned),
        tostring(config.graceSeconds)))
    return true
end

function apDeathLinkTargetsCrew()
    local config = _G.apDeathLink
    return config.offered and (config.trigger == "crew_link" or config.trigger == "crew_link_both")
end

local function triggerCoversRunEnd()
    local trigger = _G.apDeathLink.trigger
    return trigger == "ship_destroyed" or trigger == "both" or trigger == "crew_link_both"
end

local function triggerCoversCrew()
    local trigger = _G.apDeathLink.trigger
    return trigger == "crew_death" or trigger == "both" or apDeathLinkTargetsCrew()
end

local function inGracePeriod()
    if state.lastReceivedAt == nil then
        return false
    end
    local grace = (_G.apDeathLink.graceSeconds or 0) * TICKS_PER_SECOND
    return (state.ticks - state.lastReceivedAt) < grace
end

local SEND_COOLDOWN_SECONDS = 10

local function sendDeath(cause, slot)
    local config = _G.apDeathLink
    if not config.enabled then
        return false
    end
    if state.applying then
        state.ignored = state.ignored + 1
        deathLog("death not sent: it came from a received DeathLink")
        return false
    end
    if inGracePeriod() then
        state.ignored = state.ignored + 1
        deathLog("death not sent: grace period active")
        return false
    end
    -- The last crew member dying also ends the run: one event, so the others die once.
    local lastSentAt = state.lastSentAt
    if slot ~= nil then lastSentAt = state.lastTargetedAt[slot] end
    if lastSentAt ~= nil and state.ticks - lastSentAt < SEND_COOLDOWN_SECONDS * TICKS_PER_SECOND then
        state.ignored = state.ignored + 1
        deathLog("death not sent: one already went out a moment ago (" .. tostring(cause) .. ")")
        return false
    end

    state.sent = state.sent + 1
    if slot ~= nil then
        state.lastTargetedAt[slot] = state.ticks
        local ok, sent = pcall(_G.apNetSendDeathTo, slot, cause)
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT(ok and sent == true and "deathlink.sent" or "deathlink.not_sent"))
        end
        deathLog(string.format("target slot %d: %s (%s)", slot, ok and sent == true and "submitted" or "not sent", cause))
        return ok and sent == true
    end
    state.lastSentAt = state.ticks

    local sent = false
    if _G.apNetSendDeath then
        local ok, result = pcall(_G.apNetSendDeath, cause)
        if not ok then
            deathLog("send failed: " .. tostring(result))
            return false
        end
        sent = result ~= false
        deathLog((sent and "death sent: " or "death not sent, the server refused it: ") .. tostring(cause))
    else
        deathLog("(offline) would have sent a death: " .. tostring(cause))
    end

    if _G.apNotifyStatus then
        _G.apNotifyStatus(apT(sent and "deathlink.sent" or "deathlink.not_sent"))
    end
    return sent
end

function apDeathLinkSend(cause)
    return sendDeath(cause)
end

local SENT_CAUSES = {
    destroyed = "hull destroyed",
    crew = "crew wiped out",
}

function apDeathLinkOnRunEnd(cause, detail)
    local cloning = state.cloning
    local _, waiting = next(cloning)
    if apDeathLinkTargetsCrew() and (triggerCoversRunEnd() or cause == "victory" or cause == "menu") then
        state.runLost = true
        state.pendingTargets = {}
    end
    state.cloning = {}
    state.away = {}
    if cause == "victory" or cause == "menu" then
        return false
    end
    if waiting ~= nil and triggerCoversCrew() and not triggerCoversRunEnd() then
        if not apDeathLinkTargetsCrew() then
            return apDeathLinkCrewDied(waiting.name, waiting.species)
        end
        local sent = false
        for _, clone in pairs(cloning) do
            sent = apDeathLinkCrewDied(clone.name, clone.species, not clone.incoming and clone.slot or nil) or sent
        end
        return sent
    end
    if not triggerCoversRunEnd() then
        deathLog("run end '" .. tostring(cause) .. "' ignored by trigger setting")
        return false
    end
    return apDeathLinkSend(SENT_CAUSES[cause] or "ship lost")
end

function apDeathLinkCrewDied(name, species, slot)
    if not triggerCoversCrew() then
        return false
    end
    if not apDeathLinkTargetsCrew() then
        return apDeathLinkSend((species or "crew") .. " " .. (name or "crew member") .. " died")
    end
    if slot == nil or state.runLost or not _G.apDeathLink.enabled or state.applying or inGracePeriod() then
        return false
    end
    local cause = (species or "crew") .. " " .. (name or tostring(slot)) .. " died"
    if triggerCoversRunEnd() then
        -- Run-end polling can observe the same loss on its next sample.
        state.pendingTargets[#state.pendingTargets + 1] = { slot = slot, cause = cause, at = state.ticks + 15 }
        return true
    end
    return sendDeath(cause, slot)
end

-- Crew actually stationed on this ship (not a boarder on the enemy's), still alive.
local function aliveCrew(player)
    local alive = {}
    local crew = player.vCrewList
    for i = 0, crew:size() - 1 do
        local member = crew[i]
        if member ~= nil and member.iShipId == 0 and not member.bDead then
            alive[#alive + 1] = member
        end
    end
    return alive
end

local EFFECTS = {}

-- A breach and a fire in life support suffocate the crew: the run is lost and sends its own DeathLink back, and
-- the deaths bounce between players. The incident hits the other systems only.
local LIFE_SUPPORT = { oxygen = true, medbay = true, clonebay = true }

EFFECTS.major_incident = function(player)
    local candidates = {}
    local systems = player.vSystemList
    for i = 0, systems:size() - 1 do
        local system = systems[i]
        if system ~= nil and system.healthState.first > 0 and not LIFE_SUPPORT[tostring(system.name)] then
            candidates[#candidates + 1] = system
        end
    end
    if #candidates == 0 then
        return nil
    end

    local target = candidates[math.random(1, #candidates)]
    local roomId = math.floor(target.roomId)
    local label = _G.apSystemLabel and _G.apSystemLabel(target.name) or tostring(target.name)

    local damage = Hyperspace.Damage()
    damage.iDamage = 0
    damage.breachChance = 100
    damage.fireChance = 100
    damage.bFriendlyFire = true
    damage.ownerId = 0
    pcall(function()
        player:DamageArea(player:GetRoomCenter(roomId), damage, true)
    end)

    pcall(function()
        player:StartFire(roomId)
    end)

    local amount = math.min(2, math.max(0, target.healthState.first - 1))
    if amount > 0 then
        pcall(function() target:AddDamage(amount) end)
    end

    return "deathlink.effect.major", { system = label }
end

EFFECTS.crew_member = function(player)
    local alive = aliveCrew(player)
    if #alive < 2 then
        return nil
    end
    local victim = alive[math.random(1, #alive)]
    local name = victim.GetName and victim:GetName() or apT("deathlink.crew.unnamed")
    victim:Kill(true)
    if apDeathLinkTargetsCrew() and _G.apCrewLinkMarkIncoming then
        pcall(apCrewLinkMarkIncoming, victim)
        -- The last live sample may already contain the victim's target.
        local ok, id = pcall(function() return victim.extend.selfId end)
        local snapshot = ok and state.knownCrew and state.knownCrew["id" .. tostring(id)]
        if snapshot then
            snapshot.incoming = true
        end
    end
    return "deathlink.effect.crew", { name = tostring(name) }
end

EFFECTS.hull_damage = function(player)
    local hull = player.ship.hullIntegrity
    local amount = math.min(3, hull.first - 1)
    if amount <= 0 then
        return nil
    end
    player:DamageHull(amount, true)
    return "deathlink.effect.hull", { n = amount }
end

EFFECTS.boarding = function(player)
    if #aliveCrew(player) < 2 then
        return nil
    end
    local room = _G.apRandomRoomId and _G.apRandomRoomId(player) or nil
    if room == nil then
        return nil
    end
    local ok = pcall(function()
        player:AddCrewMemberFromString("", "mantis", true, room, false, true)
    end)
    if not ok then
        return nil
    end
    return "deathlink.effect.boarding"
end

EFFECTS.fire = function(player)
    local room = _G.apRandomRoomId and _G.apRandomRoomId(player) or nil
    if room == nil then
        return nil
    end
    player:StartFire(room)
    return "deathlink.effect.fire"
end

local FALLBACK_ORDER = { "hull_damage", "fire", "crew_member" }

local function applyEffect(player, wanted)
    local order = { wanted }
    for _, name in ipairs(FALLBACK_ORDER) do
        if name ~= wanted then
            order[#order + 1] = name
        end
    end
    for _, name in ipairs(order) do
        local effect = EFFECTS[name]
        if effect ~= nil then
            local ok, key, params = pcall(effect, player)
            if ok and key ~= nil then
                return key, params
            end
        end
    end
    return nil
end

function apDeathLinkReceive(source, cause)
    local config = _G.apDeathLink
    if not config.enabled then
        return false
    end

    state.received = state.received + 1
    state.lastReceivedAt = state.ticks

    local world = Hyperspace.App.world
    local player = Hyperspace.ships.player
    if world == nil or not world.bStartedGame or player == nil or player.bDestroyed then
        deathLog("death received outside a run, ignored (" .. tostring(source) .. ")")
        return false
    end

    local wanted = config.effect
    if wanted == "varied" then
        local names = { "crew_member", "fire", "hull_damage", "boarding" }
        wanted = names[math.random(1, #names)]
    end

    state.applying = true
    local key, params = applyEffect(player, wanted)
    state.applying = false

    if key == nil then
        deathLog("no effect applicable for the death of " .. tostring(source))
        if _G.apNotifyTrap then
            (_G.apNotifyAlert or _G.apNotifyTrap)(apT("deathlink.fizzled"))
        end
        return false
    end

    deathLog(string.format("death received from %s (%s) -> %s", tostring(source), tostring(cause), key))
    if _G.apNotifyAlert then
        local who = (source and source ~= "") and source or apT("deathlink.someone")
        _G.apNotifyAlert(apT("deathlink.received",
                            { who = who, effect = apT(key, params) }))
    end
    return true
end

-- Repair and boarding drones walk the ship like crew: switched off or shot down, they are not a death.
local function isDrone(member)
    local ok, drone = pcall(function() return member:IsDrone() end)
    return ok and drone == true
end

-- Temporary crew (Multiverse holograms and projections, technician drones, weapon clones) vanish on their own:
-- a spawn with a lifetime gets a death timer, a hologram without one takes no crew slot. So do pets like the
-- gnome: none of them is a crew member lost.
local function isTemporary(member)
    local ok, temporary = pcall(function()
        local extend = member.extend
        return extend.deathTimer ~= nil or extend.noSlot == true
    end)
    return ok and temporary == true
end

-- Hyperspace gives each crew member an id that stays when the player renames them; the name is the fallback.
local function crewKey(member, name)
    local ok, id = pcall(function() return member.extend.selfId end)
    if ok and id ~= nil and id >= 0 then
        return "id" .. tostring(id)
    end
    return "name:" .. name
end

-- Our crew on both ships: the living, and those already marked dead.
local function livingCrew()
    local living, dead = {}, {}
    local linked = apDeathLinkTargetsCrew() and _G.apCrewLinkSlot
    for _, ship in ipairs({ Hyperspace.ships.player, Hyperspace.ships.enemy }) do
        if ship ~= nil then
            local crew = ship.vCrewList
            for i = 0, crew:size() - 1 do
                local member = crew[i]
                if member ~= nil and member.iShipId == 0 and not isDrone(member) and not isTemporary(member) then
                    local name = tostring(member.GetName and member:GetName() or ("crew" .. i))
                    local key = crewKey(member, name)
                    local health = member.health and tonumber(member.health.first) or 1
                    if member.bDead then
                        dead[key] = health
                    else
                        living[key] = { name = name, species = member.species or "crew", health = health,
                                        onEnemy = member.currentShipId == 1,
                                        slot = linked and apCrewLinkSlot(member) or nil,
                                        incoming = linked and _G.apCrewLinkWasIncoming
                                            and apCrewLinkWasIncoming(member) or false }
                    end
                end
            end
        end
    end
    return living, dead
end

local CLONE_BAY = 13

-- Dead crew the Clone Bay may bring back: those in its queue, and those just dead aboard, who only join the
-- queue on the next frame the game runs (not at all while it is paused).
local function cloneQueue(dead)
    local queued = {}
    pcall(function()
        if not Hyperspace.ships.player:HasSystem(CLONE_BAY) then
            return
        end
        for key in pairs(dead) do
            queued[key] = true
        end
        local list = Hyperspace.CrewFactory:GetCloneReadyList(true)
        for i = 0, list:size() - 1 do
            local member = list[i]
            queued[crewKey(member, tostring(member:GetName()))] = true
        end
    end)
    return queued
end

local CREW_SCREEN_SECONDS = 2

-- A crew member who dies lies a few seconds at zero health before FTL marks them dead. One dismissed from
-- the crew screen is marked dead at once, without that moment: the player's choice, not a death. An event
-- can also kill at once, so it only counts as dismissed with the crew screen just shown.
local function dismissed(key, dead)
    local crewScreenRecent = state.crewScreenAt ~= nil
        and state.ticks - state.crewScreenAt <= CREW_SCREEN_SECONDS * TICKS_PER_SECOND
    return crewScreenRecent and dead[key] ~= nil and dead[key] <= 0 and not state.dying[key]
end

-- Events take crew away without killing them (the Engi virus, a Multiverse crew member turned into another
-- race): they leave the list at once. A death shows first, marked dead or lying at zero health. Crew left on
-- the enemy ship die with it, or when we jump away, without that moment.
local function seenDying(key, last, dead)
    return dead[key] ~= nil or state.dying[key] == true or last.onEnemy == true
end

-- Crew teleporting are on neither ship for a moment. Leaving the enemy ship, that looks like dying there.
local AWAY_SECONDS = 4

local function maybeTeleporting(key, last, dead)
    return last.onEnemy == true and dead[key] == nil and state.dying[key] ~= true
end

local function crewLost(key, last, dead, queued)
    if queued[key] then
        deathLog(tostring(last.name) .. " waits for the Clone Bay")
        state.cloning[key] = last
    else
        apDeathLinkCrewDied(last.name, last.species, not last.incoming and last.slot or nil)
    end
end

-- The hangar keeps bStartedGame on while you browse ships, and each ship shown comes with its own crew.
local function runInProgress()
    local ok, started = pcall(function()
        local app = Hyperspace.App
        return app.world.bStartedGame == true and app.menu.shipBuilder.bOpen ~= true
    end)
    return ok and started == true
end

local function sampleCrew()
    if not triggerCoversCrew() then
        state.knownCrew = nil
        return
    end

    if not runInProgress() then
        state.knownCrew = nil
        return
    end

    local ok, current, dead = pcall(livingCrew)
    if not ok then
        return
    end

    local queued = _G.apDeathLink.cloned and {} or cloneQueue(dead)
    for key, away in pairs(state.away) do
        if current[key] ~= nil then
            deathLog(tostring(away.last.name) .. " came back: no DeathLink")
            state.away[key] = nil
        elseif dead[key] ~= nil or state.ticks - away.since >= AWAY_SECONDS * TICKS_PER_SECOND then
            state.away[key] = nil
            crewLost(key, away.last, dead, queued)
        end
    end
    for key, last in pairs(state.cloning) do
        if current[key] ~= nil then
            deathLog(tostring(last.name) .. " came back from the Clone Bay: no DeathLink")
            state.cloning[key] = nil
        elseif not queued[key] then
            state.cloning[key] = nil
            apDeathLinkCrewDied(last.name, last.species, not last.incoming and last.slot or nil)
        end
    end

    -- A run loaded with someone already in the Clone Bay: they are waited for like the others.
    if state.knownCrew == nil then
        pcall(function()
            local list = Hyperspace.CrewFactory:GetCloneReadyList(true)
            for i = 0, list:size() - 1 do
                local member = list[i]
                local name = tostring(member:GetName())
                local key = crewKey(member, name)
                if current[key] == nil then
                    local linked = apDeathLinkTargetsCrew() and _G.apCrewLinkSlot
                    state.cloning[key] = { name = name, species = member.species or "crew",
                        slot = linked and apCrewLinkSlot(member) or nil,
                        incoming = linked and _G.apCrewLinkWasIncoming and apCrewLinkWasIncoming(member) or false }
                end
            end
        end)
    end

    if state.knownCrew ~= nil then
        for key, last in pairs(state.knownCrew) do
            if current[key] == nil then
                if dismissed(key, dead) then
                    deathLog(tostring(last.name) .. " was dismissed: no DeathLink")
                elseif not seenDying(key, last, dead) then
                    deathLog(tostring(last.name) .. " left the crew without dying (an event or a new race): no DeathLink")
                elseif maybeTeleporting(key, last, dead) then
                    deathLog(tostring(last.name) .. " left the enemy ship: a teleport, or lost with it?")
                    state.away[key] = { last = last, since = state.ticks }
                else
                    crewLost(key, last, dead, queued)
                end
                state.dying[key] = nil
            end
        end
    end
    for key, member in pairs(current) do
        state.dying[key] = member.health <= 0 or nil
    end
    state.knownCrew = current
end

local previousOnRunEnd = _G.apOnRunEnd
_G.apOnRunEnd = function(cause, detail)
    if previousOnRunEnd then
        apTry(TAG, previousOnRunEnd, cause, detail)
    end
    apTry(TAG, apDeathLinkOnRunEnd, cause, detail)
end

local sampleDivider = 0

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    state.ticks = state.ticks + 1
    local waiting = state.pendingTargets
    if #waiting > 0 and waiting[1].at <= state.ticks then
        state.pendingTargets = {}
        for _, pending in ipairs(waiting) do
            if pending.at <= state.ticks then
                sendDeath(pending.cause, pending.slot)
            else
                state.pendingTargets[#state.pendingTargets + 1] = pending
            end
        end
    end
    sampleDivider = (sampleDivider + 1) % 30
    if sampleDivider == 0 and _G.apDeathLink.enabled then
        sampleCrew()
    end
end)

if Defines.RenderEvents.TABBED_WINDOW ~= nil then
    script.on_render_event(Defines.RenderEvents.TABBED_WINDOW, function() end, function(tab)
        if tab == "crew" then
            state.crewScreenAt = state.ticks
        end
    end)
end

script.on_init(function()
    state.pendingTargets = {}
    state.lastTargetedAt = {}
    state.runLost = false
    state.knownCrew = nil
    state.dying = {}
    state.cloning = {}
    state.away = {}
    state.crewScreenAt = nil
    state.lastSentAt = nil
    state.lastReceivedAt = nil
end)

function apDeathLinkStatus()
    local config = _G.apDeathLink
    deathLog(string.format("DeathLink %s | trigger=%s effect=%s grace=%ss",
        config.enabled and "active" or "inactive", config.trigger, config.effect,
        tostring(config.graceSeconds)))
    deathLog(string.format("  sent=%d received=%d ignored=%d%s",
        state.sent, state.received, state.ignored,
        inGracePeriod() and " (grace period active)" or ""))
end

deathLog("DeathLink module loaded (console: LUA apDeathLinkStatus())")
