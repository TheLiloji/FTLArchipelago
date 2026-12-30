local TAG = "[AP-death] "

-- The whole name: FTL shortens long names in a continued run (crewnames.lua).
local function crewName(member)
    if _G.apCrewFullName then
        return _G.apCrewFullName(member)
    end
    return tostring(member:GetName())
end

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

_G.apDeathLinkTriggers = { ship_destroyed = true, crew_death = true, both = true, crew_link = true,
                           crew_link_both = true }
_G.apDeathLinkEffects = {
    major_incident = true, crew_member = true, hull_damage = true, fire = true,
    boarding = true, varied = true, ship_kill = true,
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
    -- The crew link: deaths for one player each, held a moment with crew_link_both in case the run is lost.
    pending = {},
    lastSentTo = {},
    oldServerTold = false,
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
    for _, key in ipairs({ "enabled", "toggle", "trigger", "effect", "cloned", "graceSeconds", "crew" }) do
        if settings[key] ~= nil then
            config[key] = settings[key]
        end
    end
    config.offered = config.enabled == true
    if _G.apCrewLinkConfigure then
        apCrewLinkConfigure(apDeathLinkCrewLink() and config.crew or {})
    end
    state.pending = {}
    state.oldServerTold = false
    if config.offered and config.toggle ~= false and apDeathLinkRemembered() then
        config.enabled = false
    end
    deathLog(string.format("configure: enabled=%s trigger=%s effect=%s cloned=%s grace=%ss",
        tostring(config.enabled), config.trigger, config.effect, tostring(config.cloned),
        tostring(config.graceSeconds)))
    return true
end

-- crew_link: a crew member named after a player sends the death to that player only.
function apDeathLinkCrewLink()
    local config = _G.apDeathLink
    return config.offered == true and (config.trigger == "crew_link" or config.trigger == "crew_link_both")
end

local function triggerCoversRunEnd()
    local trigger = _G.apDeathLink.trigger
    return trigger == "ship_destroyed" or trigger == "both" or trigger == "crew_link_both"
end

local function triggerCoversCrew()
    local trigger = _G.apDeathLink.trigger
    return trigger == "crew_death" or trigger == "both" or trigger == "crew_link" or trigger == "crew_link_both"
end

local function inGracePeriod()
    if state.lastReceivedAt == nil then
        return false
    end
    local grace = (_G.apDeathLink.graceSeconds or 0) * TICKS_PER_SECOND
    return (state.ticks - state.lastReceivedAt) < grace
end

local SEND_COOLDOWN_SECONDS = 10

function apDeathLinkSend(cause)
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
    if state.lastSentAt ~= nil and state.ticks - state.lastSentAt < SEND_COOLDOWN_SECONDS * TICKS_PER_SECOND then
        state.ignored = state.ignored + 1
        deathLog("death not sent: one already went out a moment ago (" .. tostring(cause) .. ")")
        return false
    end

    state.sent = state.sent + 1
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

-- The crew link only works from Archipelago 0.6.8: an older server would send the death to everyone.
local function tellOldServer()
    if state.oldServerTold then return end
    state.oldServerTold = true
    deathLog("crew link: the server is older than Archipelago 0.6.8, no death can go to a single player")
    if _G.apNotifyAlert then _G.apNotifyAlert(apT("deathlink.crew_link.old_server")) end
end

function apDeathLinkOldServer()
    return state.oldServerTold == true
end

local function sendDeathTo(slot, name, cause)
    local config = _G.apDeathLink
    if not config.enabled then
        return false
    end
    if state.applying or inGracePeriod() then
        state.ignored = state.ignored + 1
        deathLog("crew link: death for " .. tostring(name) .. " not sent (received DeathLink or grace period)")
        return false
    end
    local last = state.lastSentTo[slot]
    if last ~= nil and state.ticks - last < SEND_COOLDOWN_SECONDS * TICKS_PER_SECOND then
        state.ignored = state.ignored + 1
        deathLog("crew link: one already went to " .. tostring(name) .. " a moment ago")
        return false
    end
    if not (_G.apNetConnected and apNetConnected()) or _G.apNetSendDeathTo == nil then
        deathLog("(offline) crew link would have sent a death to " .. tostring(name) .. ": " .. tostring(cause))
        if _G.apNotifyStatus then _G.apNotifyStatus(apT("deathlink.not_sent")) end
        return false
    end
    if _G.apNetTargetedDeathSupported and not apNetTargetedDeathSupported() then
        tellOldServer()
        return false
    end
    local ok, sent = pcall(apNetSendDeathTo, slot, cause)
    sent = ok and sent == true
    deathLog(string.format("crew link: death %s to slot %d (%s): %s", sent and "sent" or "not sent", slot,
        tostring(name), tostring(cause)))
    if sent then
        state.sent = state.sent + 1
        state.lastSentTo[slot] = state.ticks
    end
    if _G.apNotifyStatus then
        _G.apNotifyStatus(sent and apT("deathlink.sent_to", { who = name }) or apT("deathlink.not_sent"))
    end
    return sent
end

-- Long enough for the run-end check to see a lost crew (16 polls of 15 frames).
local HOLD_SECONDS = 5

local SENT_CAUSES = {
    destroyed = "hull destroyed",
    crew = "crew wiped out",
}

function apDeathLinkOnRunEnd(cause, detail)
    local cloning, known = state.cloning, state.knownCrew
    state.cloning = {}
    state.away = {}
    if cause == "victory" or cause == "menu" then
        return false
    end
    if triggerCoversCrew() and not triggerCoversRunEnd() then
        -- The last deaths come with the end screen, before the crew check sees them: the crew it still counted
        -- alive are the dead of a lost crew, and with the crew link those of a destroyed ship too (each crew
        -- member stands for a player). Then the next look at the crew starts over, so none is counted twice.
        local victims = {}
        for _, last in pairs(cloning) do victims[#victims + 1] = last end
        if known ~= nil and (cause == "crew" or (cause == "destroyed" and apDeathLinkCrewLink())) then
            for _, last in pairs(known) do victims[#victims + 1] = last end
        end
        state.knownCrew = nil
        state.dying = {}
        local any = false
        for _, last in ipairs(victims) do
            any = apDeathLinkCrewDied(last.name, last.species, last.slot) or any
        end
        if #victims > 0 then
            return any
        end
    end
    if not triggerCoversRunEnd() then
        deathLog("run end '" .. tostring(cause) .. "' ignored by trigger setting")
        return false
    end
    -- crew_link_both: the lost run is the one death, for everyone; the crew deaths it held go nowhere.
    if #state.pending > 0 then
        deathLog(string.format("crew link: %d held death(s) dropped, the lost run sends one for all",
            #state.pending))
        state.pending = {}
    end
    return apDeathLinkSend(SENT_CAUSES[cause] or "ship lost")
end

function apDeathLinkCrewDied(name, species, slot)
    if not triggerCoversCrew() then
        return false
    end
    local cause = (species or "crew") .. " " .. (name or "unnamed") .. " died"
    if not apDeathLinkCrewLink() then
        return apDeathLinkSend(cause)
    end
    if slot == nil then
        deathLog("crew link: " .. tostring(name) .. " stood for no player, no DeathLink")
        return false
    end
    if triggerCoversRunEnd() then
        state.pending[#state.pending + 1] = { slot = slot, name = name, cause = cause,
                                              at = state.ticks + HOLD_SECONDS * TICKS_PER_SECOND }
        return true
    end
    return sendDeathTo(slot, name, cause)
end

local function sendHeld()
    if #state.pending == 0 or state.pending[1].at > state.ticks then
        return
    end
    local held = state.pending
    state.pending = {}
    for _, entry in ipairs(held) do
        if entry.at <= state.ticks then
            sendDeathTo(entry.slot, entry.name, entry.cause)
        else
            state.pending[#state.pending + 1] = entry
        end
    end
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
    local name = victim.GetName and crewName(victim) or apT("deathlink.crew.unnamed")
    victim:Kill(true)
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

-- Classic Death Link, only when the YAML asks for it: the hull goes to 0 and the run is lost. The death this
-- loss would send back is held by the grace period.
EFFECTS.ship_kill = function(player)
    local hull = player.ship.hullIntegrity
    if hull.first <= 0 then
        return nil
    end
    player:DamageHull(hull.first, true)
    return "deathlink.effect.ship_kill"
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

local function linkedSlot(member)
    if not apDeathLinkCrewLink() or _G.apCrewLinkSlot == nil then return nil end
    local ok, slot = pcall(apCrewLinkSlot, member)
    return ok and slot or nil
end

-- Our crew on both ships: the living, and those already marked dead.
local function livingCrew()
    local living, dead = {}, {}
    for _, ship in ipairs({ Hyperspace.ships.player, Hyperspace.ships.enemy }) do
        if ship ~= nil then
            local crew = ship.vCrewList
            for i = 0, crew:size() - 1 do
                local member = crew[i]
                if member ~= nil and member.iShipId == 0 and not isDrone(member) and not isTemporary(member) then
                    local name = tostring(member.GetName and crewName(member) or ("crew" .. i))
                    local key = crewKey(member, name)
                    local health = member.health and tonumber(member.health.first) or 1
                    if member.bDead then
                        dead[key] = health
                    else
                        living[key] = { name = name, species = member.species or "crew", health = health,
                                        onEnemy = member.currentShipId == 1, slot = linkedSlot(member) }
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
            queued[crewKey(member, crewName(member))] = true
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
        apDeathLinkCrewDied(last.name, last.species, last.slot)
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
            apDeathLinkCrewDied(last.name, last.species, last.slot)
        end
    end

    -- A run loaded with someone already in the Clone Bay: they are waited for like the others.
    if state.knownCrew == nil then
        pcall(function()
            local list = Hyperspace.CrewFactory:GetCloneReadyList(true)
            for i = 0, list:size() - 1 do
                local member = list[i]
                local name = crewName(member)
                local key = crewKey(member, name)
                if current[key] == nil then
                    state.cloning[key] = { name = name, species = member.species or "crew",
                                           slot = linkedSlot(member) }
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
    sampleDivider = (sampleDivider + 1) % 30
    if sampleDivider == 0 and _G.apDeathLink.enabled then
        sampleCrew()
        if not state.oldServerTold and apDeathLinkCrewLink() and _G.apNetConnected and apNetConnected()
            and _G.apNetTargetedDeathSupported and not apNetTargetedDeathSupported() then
            tellOldServer()
        end
    end
    if _G.apDeathLink.enabled then
        sendHeld()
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
    state.knownCrew = nil
    state.dying = {}
    state.cloning = {}
    state.away = {}
    state.crewScreenAt = nil
    state.lastSentAt = nil
    state.lastReceivedAt = nil
    state.pending = {}
    state.lastSentTo = {}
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
