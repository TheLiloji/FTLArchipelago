local TAG = "[AP-crewnames] "

local function namesLog(message)
    log(TAG .. message)
end

-- crew_names: the starting crew of a new run, then each crew member who joins, takes the name of another player
-- of the multiworld, then (multiworld_and_team) of someone who made or tested the mod. Once every name is aboard,
-- FTL's own stay. A continued run keeps the names it was saved with.
-- The people thanked in the README, in short ASCII forms (FTL's own names go up to 15 letters).
local TEAM = { "Liloji", "Trapper", "Eto", "File Missing", "Yunus", "Tom", "Rhythm", "Otto", "Cigogne", "SynthKat",
               "Astron", "Three", "Mulac", "Richard", "Nowi", "Maple", "Jam", "Wyndrose", "Fletchy", "Mongolico",
               "Simba", "Roobyroo", "Studkid", "Duck", "Kholdstare", "Nefrasky" }

local config = { mode = "vanilla", players = {} }

-- FTL's fonts only draw plain ASCII: a slot name with anything else would show holes.
local function drawable(name)
    return type(name) == "string" and name:match("^[ -~]+$") ~= nil and name:match("%S") ~= nil
end

function apCrewNamesConfigure(mode, players)
    config.mode = (mode == "multiworld" or mode == "multiworld_and_team") and mode or "vanilla"
    config.players = {}
    for _, name in ipairs(type(players) == "table" and players or {}) do
        if drawable(name) then
            config.players[#config.players + 1] = name
        end
    end
    namesLog(string.format("mode %s, %d player name(s)", config.mode, #config.players))
end

-- The crew link (death_link_trigger crew_link): the players a crew member can stand for, those with DeathLink
-- first. Their names come before any other, even with crew_names vanilla.
local links = { order = {}, slotOf = {}, nameOf = {} }

function apCrewLinkConfigure(players)
    links = { order = {}, slotOf = {}, nameOf = {} }
    for _, entry in ipairs(type(players) == "table" and players or {}) do
        local slot, name = type(entry) == "table" and tonumber(entry.slot) or nil, type(entry) == "table" and entry.name
        -- A player without Death Link would lose nothing: their crew member would be one to sacrifice for free.
        if slot and slot > 0 and slot % 1 == 0 and drawable(name) and links.slotOf[name] == nil
            and links.nameOf[slot] == nil and entry.death_link ~= false then
            links.order[#links.order + 1] = name
            links.slotOf[name] = slot
            links.nameOf[slot] = name
        end
    end
    namesLog(string.format("crew link: %d player(s)", #links.order))
end

local function linkKey(member)
    local ok, id = pcall(function() return member.extend.selfId end)
    if ok and type(id) == "number" and id >= 0 then
        return "ap_crewlink_" .. tostring(math.floor(id))
    end
end

-- FTL shortens a long name when it loads a saved run ("Berserker" comes back as "Berserk."); the whole name
-- stays in crewNameLong. Every comparison uses the whole name, or a continued run loses its links.
local function fullName(member)
    local ok, long = pcall(function() return member.blueprint.crewNameLong:GetText() end)
    if ok and long ~= nil and tostring(long) ~= "" then
        return tostring(long)
    end
    return tostring(member:GetName())
end
_G.apCrewFullName = fullName

-- The slot a crew member stands for: set when the mod gave the name (kept with the run), and only while the
-- crew member still bears it. A crew member FTL happened to name like a player stands for no one.
function apCrewLinkSlot(member)
    local key = linkKey(member)
    if key == nil then return nil end
    local ok, slot = pcall(function() return Hyperspace.playerVariables[key] end)
    slot = ok and tonumber(slot) or 0
    if slot > 0 and links.nameOf[slot] ~= nil and links.nameOf[slot] == fullName(member) then
        return slot
    end
    return nil
end

function apCrewNamesPool()
    local pool = {}
    for _, name in ipairs(links.order) do
        pool[#pool + 1] = name
    end
    if config.mode == "vanilla" then
        return pool
    end
    for _, name in ipairs(config.players) do
        if links.slotOf[name] == nil then
            pool[#pool + 1] = name
        end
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
    return "name:" .. fullName(member)
end

local function runInProgress()
    local ok, started = pcall(function()
        local app = Hyperspace.App
        return app.world.bStartedGame == true and app.menu.shipBuilder.bOpen ~= true
    end)
    return ok and started == true
end

-- Multiverse's unique characters keep their own names: they are people of its story.
local function unique(member)
    local ok, species = pcall(function() return tostring(member.species or "") end)
    return ok and species:match("^unique") ~= nil
end

-- Our own crew aboard, alive: what gets a name.
local function ownCrew()
    local crew = {}
    local list = Hyperspace.ships.player.vCrewList
    for i = 0, list:size() - 1 do
        local member = list[i]
        if member ~= nil and member.iShipId == 0 and not member.bDead and not memberIs(member, "IsDrone")
            and not temporary(member) and not unique(member) then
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

-- The crew aboard when a run is continued is known and keeps its names; a new run's starting crew is renamed
-- like the crew members who join later.
local known = nil
local renameStart = false

-- Names taken: the living crew's, and those of the dead the Clone Bay will bring back.
local function namesInUse(crew)
    local used = {}
    for _, other in ipairs(crew) do
        used[fullName(other)] = true
    end
    pcall(function()
        local list = Hyperspace.ships.player.vCrewList
        for i = 0, list:size() - 1 do
            used[fullName(list[i])] = true
        end
        -- The game keeps the dead in that list even without a Clone Bay: they only matter with one.
        if not Hyperspace.ships.player:HasSystem(13) then return end
        local queue = Hyperspace.CrewFactory:GetCloneReadyList(true)
        for i = 0, queue:size() - 1 do
            used[fullName(queue[i])] = true
        end
    end)
    return used
end

local function giveName(member, crew, pool)
    if #pool == 0 then
        return
    end
    local used = namesInUse(crew)
    used[fullName(member)] = nil
    for _, name in ipairs(pool) do
        if not used[name] then
            local before = fullName(member)
            if rename(member, name) then
                namesLog(before .. " joins as " .. name)
                local key, slot = linkKey(member), links.slotOf[name]
                if key and slot then
                    Hyperspace.playerVariables[key] = slot
                    namesLog(name .. " stands for slot " .. tostring(slot) .. " (crew link)")
                end
            end
            return
        end
    end
end

-- The crew members who stand for a player, by Hyperspace id: what the crew boxes mark.
local linkedIds = {}

local function noteLinks(crew)
    linkedIds = {}
    if #links.order == 0 then return end
    for _, member in ipairs(crew) do
        local slot = apCrewLinkSlot(member)
        if slot then
            linkedIds[math.floor(member.extend.selfId)] = links.nameOf[slot]
        end
    end
end

-- Names of the crew aboard who stand for a player, for the dashboard.
function apCrewLinkAboard()
    local names = {}
    for _, name in pairs(linkedIds) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

-- Someone stands for each player while the crew allows it: when the crew member of a player dies, a crew
-- member who stands for no one takes their name at once (a recruit later, if nobody is free). Never two for the
-- same player. The dead the Clone Bay will bring back still stand for theirs.
local function standing(crew)
    local slots = {}
    for _, member in ipairs(crew) do
        local slot = apCrewLinkSlot(member)
        if slot then slots[slot] = true end
    end
    pcall(function()
        if not Hyperspace.ships.player:HasSystem(13) then return end
        local queue = Hyperspace.CrewFactory:GetCloneReadyList(true)
        for i = 0, queue:size() - 1 do
            local slot = apCrewLinkSlot(queue[i])
            if slot then slots[slot] = true end
        end
    end)
    return slots
end

local function relink(crew)
    if #links.order == 0 then return end
    local slots = standing(crew)
    local free = {}
    for _, member in ipairs(crew) do
        -- Free: never given a player's name. One the player renamed away from it stays as they chose.
        local key = linkKey(member)
        if key ~= nil and (tonumber(Hyperspace.playerVariables[key]) or 0) == 0 then
            free[#free + 1] = member
        end
    end
    for _, name in ipairs(links.order) do
        local slot = links.slotOf[name]
        if not slots[slot] and #free > 0 then
            local member = table.remove(free, 1)
            local before = fullName(member)
            if rename(member, name) then
                Hyperspace.playerVariables[linkKey(member)] = slot
                slots[slot] = true
                namesLog(before .. " now stands for " .. name .. " (slot " .. tostring(slot) .. ")")
                if _G.apNotifyStatus then
                    apNotifyStatus(apT("crew.link.moved", { old = before, who = name }))
                end
            end
        end
    end
end

local function sample()
    if not runInProgress() or Hyperspace.ships.player == nil then
        known = nil
        linkedIds = {}
        return
    end
    local crew = ownCrew()
    local pool = apCrewNamesPool()
    if known == nil then
        known = {}
        local starting = renameStart
        renameStart = false
        for _, member in ipairs(crew) do
            known[crewKey(member)] = true
            if starting then
                giveName(member, crew, pool)
            end
        end
        relink(crew)
        noteLinks(crew)
        return
    end
    for _, member in ipairs(crew) do
        local key = crewKey(member)
        if not known[key] then
            known[key] = true
            giveName(member, crew, pool)
        end
    end
    relink(crew)
    noteLinks(crew)
end

local divider = 0
script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    divider = (divider + 1) % 30
    if divider == 0 then
        apTry(TAG, sample)
    end
end)

-- Each player of the crew link has a colour, in the order of the list: the crew member who stands for them wears
-- it on their crew box and on the floor under their feet, so two of them are told apart at a glance.
local PALETTE = {
    { 1.00, 0.55, 0.00 }, { 0.00, 0.78, 1.00 }, { 0.92, 0.25, 0.80 }, { 1.00, 0.86, 0.00 },
    { 0.30, 0.45, 1.00 }, { 0.55, 0.92, 0.25 }, { 1.00, 0.45, 0.55 }, { 0.65, 0.40, 1.00 },
}

function apCrewLinkColor(name)
    for index, other in ipairs(links.order) do
        if other == name then
            return PALETTE[(index - 1) % #PALETTE + 1]
        end
    end
end

local function glColor(rgb, alpha)
    return Graphics.GL_Color(rgb[1], rgb[2], rgb[3], alpha)
end

-- The Archipelago badge on the crew box of each crew member who stands for a player; hovered, it says who.
local BADGE = "systemUI/weapbox_icon_W_ap.png"
local BADGE_SIZE = 13

local function drawBadges()
    if next(linkedIds) == nil or not runInProgress() or _G.apNetCrewBoxes == nil then return end
    local texture = _G.apUi and apUi.image(BADGE)
    if texture == nil then return end
    local mx, my = -1, -1
    if _G.apMousePosition then mx, my = apMousePosition(-1, -1) end
    for _, box in ipairs(apNetCrewBoxes()) do
        local name = linkedIds[box.id]
        if name then
            local rgb = apCrewLinkColor(name)
            if rgb then
                Graphics.CSurface.GL_DrawRectOutline(box.x, box.y, box.w, box.h, glColor(rgb, 1), 2)
            end
            -- On the portrait's lower corner: the name can be longer than the box and runs past its right edge.
            local x, y = box.x + 2, box.y + box.h - BADGE_SIZE - 2
            apUi.blit(texture, x, y, BADGE_SIZE, BADGE_SIZE, 1)
            if mx >= x and mx < x + BADGE_SIZE and my >= y and my < y + BADGE_SIZE then
                Hyperspace.Mouse.tooltip = apT("crew.link.badge", { who = name })
            end
        end
    end
end

-- Not over a window of the mod (the dashboard, the run start menu): the frames belong to the crew boxes under it.
script.on_render_event(Defines.RenderEvents.GUI_CONTAINER, function() end, function()
    if (_G.apDashboardOpen and apDashboardOpen()) or (_G.apLoadoutOpen and apLoadoutOpen()) then return end
    apTry(TAG, drawBadges)
end)

-- In the ship, after its floor and before the crew: a disc of the player's colour under each linked crew member,
-- on whichever ship they stand (a boarding party too).
local DISC_RADIUS = 15

local function drawDiscs(ship)
    if next(linkedIds) == nil or not runInProgress() then return end
    local shipId = ship and ship.iShipId
    for _, owner in ipairs({ Hyperspace.ships.player, Hyperspace.ships.enemy }) do
        if owner ~= nil then
            local list = owner.vCrewList
            for i = 0, list:size() - 1 do
                local member = list[i]
                local name = member and member.iShipId == 0 and not member.bDead
                    and member.currentShipId == shipId and linkedIds[math.floor(member.extend.selfId)]
                local rgb = name and apCrewLinkColor(name)
                if rgb then
                    Graphics.CSurface.GL_DrawCircle(member.x, member.y, DISC_RADIUS, glColor(rgb, 0.55))
                end
            end
        end
    end
end

if Defines.RenderEvents.SHIP_FLOOR ~= nil then
    script.on_render_event(Defines.RenderEvents.SHIP_FLOOR, function() end, function(ship)
        apTry(TAG, drawDiscs, ship)
    end)
end

script.on_init(function(newGame)
    known = nil
    renameStart = newGame == true
end)

script.on_internal_event(Defines.InternalEvents.MAIN_MENU, function()
    known = nil
    linkedIds = {}
end)

namesLog("crew names module loaded")
