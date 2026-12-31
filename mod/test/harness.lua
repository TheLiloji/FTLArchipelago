local function vector(items)
    local store = items or {}
    return setmetatable({}, {
        __index = function(_, key)
            if key == "size" then
                return function() return #store end
            end
            if key == "push_back" then
                return function(_, value) store[#store + 1] = value end
            end
            if key == "_store" then
                return store
            end
            if type(key) == "number" then
                return store[key + 1]
            end
            return nil
        end,
        __len = function() return #store end,
    })
end

local function pair(first, second)
    return { first = first, second = second }
end

local sim = {
    log = {},
    screen = {},
    handlers = {},
    initHandlers = {},
    loadHandlers = {},
    gameEventHandlers = {},
    renderHandlers = {},
    ticks = 0,
}

_G.sim = sim

local function makeSystem(name, level, maxLevel, roomId, shipId)
    return {
        name = name,
        _shipObj = { iShipId = shipId or 0 },
        bpCost = 0,
        powerState = pair(level, level),
        maxLevel = maxLevel or 8,
        healthState = pair(2, 2),
        iSystemType = name,
        roomId = roomId or 0,
        iHackEffect = 0,
        bUnderAttack = false,
        AddDamage = function(self, amount)
            self.healthState.first = math.max(0, self.healthState.first - amount)
        end,
        UpgradeSystem = function(self, amount)
            local before = self.powerState.second
            self.powerState.second = math.min(self.maxLevel, before + amount)
            return self.powerState.second > before
        end,
    }
end

local nextCrewId = 0

-- Multiverse unique crew draw on a base race's sprites: species -> animBase, as Hyperspace reads it.
local ANIM_BASES = { unique_turzil = "engi", unique_tully = "human", unique_jerry_pony = "pony", unique_gnome = "gnome" }

local function makeCrew(name, species, shipId)
    nextCrewId = nextCrewId + 1
    local animBase = ANIM_BASES[species] or species or "human"
    local member
    member = {
        _name = name,
        -- FTL keeps the whole name here; GetName gives the short one a continued run shows ("Berserk.").
        blueprint = { crewNameLong = { GetText = function() return member._long or member._name end } },
        extend = {
            selfId = nextCrewId,
            GetDefinition = function(self) return { animBase = animBase } end,
        },
        species = species or "human",
        iShipId = shipId or 0,
        currentShipId = shipId or 0,
        bDead = false,
        health = pair(100, 100),
        GetName = function(self) return self._name end,
        SetName = function(self, text) self._name = text.data self._long = text.data end,
        CountForVictory = function(self) return not self.bDead end,
        IsDead = function(self) return self.bDead end,
        Kill = function(self) self.bDead = true end,
        maitrises = {},
        MasterSkill = function(self, id) self.maitrises[#self.maitrises + 1] = id end,
        bMindControlled = false,
        SetMindControl = function(self, controlled) self.bMindControlled = controlled == true end,
        OutOfGame = function(self) return false end,
        IsDrone = function(self) return self.species == "battle" or self.species == "repair" end,
        IsTelepathic = function(self) return self.species == "slug" end,
    }
    return member
end

local function makeShip(shipId)
    local rooms = {}
    for i = 0, 5 do
        rooms[#rooms + 1] = { iRoomId = i }
    end

    local ship = {
        _targetable = { hostile = shipId == 1 },
        iShipId = shipId or 0,
        bDestroyed = false,
        fuel_count = 16,
        currentScrap = 0,
        _scrapCalls = {},
        _scrapWentNegative = false,
        _missiles = 8,
        _droneParts = 2,
        _augments = {},
        _fires = {},
        _breaches = 0,
        _crewCap = 8,
        ship = {
            hullIntegrity = pair(30, 30),
            vRoomList = vector(rooms),
        },
        myBlueprint = { blueprintName = "PLAYER_SHIP_HARD" },
        _weapons = {},
        _removed = {},
    }

    ship.vSystemList = vector({
        makeSystem("shields", 2, 8, 1),
        makeSystem("engines", 2, 8, 2),
        makeSystem("weapons", 3, 8, 3),
        makeSystem("oxygen", 1, 3, 4),
        makeSystem("pilot", 1, 3, 5),
    })
    -- Every room full of air; the oxygen system is the one in vSystemList.
    local oxygen = ship.vSystemList[3]
    local levels = {}
    for i = 1, #rooms do
        levels[i] = 100
    end
    oxygen.oxygenLevels = vector(levels)
    oxygen.Functioning = function(self)
        return self.powerState.first > 0 and self.healthState.first > 0
    end
    -- Hyperspace hooks EmptyOxygen into doing nothing outside the ship builder.
    oxygen.EmptyOxygen = function() end
    oxygen.ModifyRoomOxygen = function(self, roomId, amount)
        if roomId < 0 or roomId >= self.oxygenLevels:size() then
            error("Invalid roomId: " .. tostring(roomId))
        end
        local store = self.oxygenLevels._store
        store[roomId + 1] = math.max(0, math.min(100, store[roomId + 1] + amount))
    end
    ship.oxygenSystem = oxygen
    ship.vCrewList = vector({
        makeCrew("Ruwen", "human", 0),
        makeCrew("Zoltan", "energy", 0),
        makeCrew("Grokk", "rock", 0),
    })

    function ship:ModifyScrapCount(n, income)
        self.currentScrap = self.currentScrap + n
        self._scrapCalls[#self._scrapCalls + 1] = { n = n, income = income }
        if self.currentScrap < 0 then
            self._scrapWentNegative = true
            sim.scrapWentNegativeIn = sim.scrapWentNegativeIn or {}
            local key = tostring(sim.currentTestName or "?")
            sim.scrapWentNegativeIn[key] = (sim.scrapWentNegativeIn[key] or 0) + 1
        end
    end
    local function noteNegative(what, value)
        if value >= 0 then
            return
        end
        sim.resourceNegativeIn = sim.resourceNegativeIn or {}
        local key = tostring(sim.currentTestName or "?") .. " / " .. what
        sim.resourceNegativeIn[key] = (sim.resourceNegativeIn[key] or 0) + 1
    end
    ship._noteNegative = noteNegative

    function ship:ModifyMissileCount(n)
        self._missiles = self._missiles + n
        noteNegative("missiles", self._missiles)
    end
    function ship:ModifyDroneCount(n)
        self._droneParts = self._droneParts + n
        noteNegative("drone parts", self._droneParts)
    end
    function ship:DamageHull(n)
        local before = self.ship.hullIntegrity.first
        self.ship.hullIntegrity.first = math.min(
            self.ship.hullIntegrity.second, before - n)
        if self.ship.hullIntegrity.first <= 0 then
            self.ship.hullIntegrity.first = 0
            self.bDestroyed = true
        end
        return before - self.ship.hullIntegrity.first
    end
    function ship:CountCrew(boarders)
        local n = 0
        for i = 0, self.vCrewList:size() - 1 do
            if not self.vCrewList[i].bDead then n = n + 1 end
        end
        return n
    end
    function ship:StartFire(roomId) self._fires[#self._fires + 1] = roomId end
    ship._breachRooms = {}
    function ship.ship:GetHullBreaches(onlyDamaged)
        return vector(sim.hullBreaches or {})
    end

    function ship.ship:BreachRandomHull(roomId)
        ship._breaches = ship._breaches + 1
        ship._breachRooms[#ship._breachRooms + 1] = roomId
        return true
    end
    function ship:DamageArea(_, damage)
        if damage.breachChance and damage.breachChance > 0 then
            self._breaches = self._breaches + 1
        end
        if damage.iDamage and damage.iDamage > 0 then
            self:DamageHull(damage.iDamage)
        end
        return true
    end
    function ship:GetRandomRoomCenter() return { x = 100, y = 100 } end
    function ship:GetRoomCenter(roomId) return { x = roomId * 10, y = roomId * 10 } end
    function ship:IsCrewFull()
        local alive = 0
        for i = 0, self.vCrewList:size() - 1 do
            if not self.vCrewList[i].bDead then alive = alive + 1 end
        end
        return alive >= self._crewCap
    end
    function ship:AddCrewMemberFromString(name, race, intruder, roomId, _, _)
        local hostile = intruder == true
        local crew = makeCrew(name ~= "" and name or ("Crew" .. self.vCrewList:size()),
                              race, hostile and 1 or 0)
        crew.intruder = hostile
        crew.iRoomId = roomId
        self.vCrewList:push_back(crew)
        return crew
    end
    function ship:AddAugmentation(name) self._augments[#self._augments + 1] = name end
    function ship:GetAugmentationList() return vector(ship._augments) end
    function ship:HasAugmentation(name)
        for _, held in ipairs(self._augments) do
            if held == name then return true end
        end
        return false
    end
    function ship:SelectRandomCrew()
        for i = 0, self.vCrewList:size() - 1 do
            local crew = self.vCrewList[i]
            if not crew.bDead then return crew end
        end
        return nil
    end
    function ship:RemoveSystem(systemType)
        ship._removed[#ship._removed + 1] = systemType
        if (ship._systemsHeld or {})[systemType] then
            ship._systemsHeld[systemType] = nil
            if sim.systemLimit ~= nil then sim.mainSystemsUsed = math.max(0, (sim.mainSystemsUsed or 0) - 1) end
        end
    end
    function ship:GetWeaponList() return vector(ship._weapons) end
    function ship:RemoveItem(name, _)
        for i, held in ipairs(ship._weapons) do
            if held.blueprint.name == name then
                table.remove(ship._weapons, i)
                return
            end
        end
        for i, held in ipairs(sim.cargo) do
            if held == name then
                table.remove(sim.cargo, i)
                return
            end
        end
        for i, held in ipairs(ship._augments) do
            if held == name then
                table.remove(ship._augments, i)
                return
            end
        end
    end
    function ship:GetSystem(_) return nil end
    function ship:HasSystem(id) return (self._systemsHeld or {})[id] == true end
    -- systemInfo lists the systems the hull has a place for, as the game's blueprint does.
    ship.myBlueprint.systemInfo = setmetatable({}, { __index = function(_, id)
        if (sim.hullPlaces or {})[id] then
            return { location = { size = function() return 1 end } }
        end
        return nil
    end })
    function ship:CanFitSystem(id)
        if sim.systemLimit ~= nil then
            return (sim.mainSystemsUsed or 0) < sim.systemLimit
        end
        return (sim.systemSlotsFree or 8) > 0
    end
    function ship:CanFitSubsystem(id) return (sim.systemSlotsFree or 8) > 0 end
    function ship:AddSystem(id)
        self._systemsHeld = self._systemsHeld or {}
        self._systemsHeld[id] = true
        sim.systemsAdded = (sim.systemsAdded or 0) + 1
        -- When a test asks for it, the new system is built at the level FTL gives it (Drone Control at 2).
        if sim.buildAddedSystems then
            local name = Hyperspace.ShipSystem.SystemIdToName(id)
            local level = (sim.addedSystemLevels or {})[name] or 1
            self.vSystemList:push_back(makeSystem(name, level, 8))
        end
        -- With a system limit set, a main system takes a slot like in Hyperspace.
        if sim.systemLimit ~= nil then
            sim.mainSystemsUsed = (sim.mainSystemsUsed or 0) + 1
        end
        return 1
    end

    return ship
end

sim.makeShip = makeShip
sim.makeCrew = makeCrew
sim.vector = vector

function sim.makeLocation()
    return {
        boss = false,
        planet = { tex = nil, x = 0, y = 0, w = 0, h = 0 },
        space = { tex = nil, x = 0, y = 0, w = 0, h = 0 },
        planetImage = "",
        spaceImage = "",
        loc = { x = 0, y = 0 },
    }
end

local function resetWorld()
    sim.player = makeShip(0)
    sim.cloneQueue = {}
    sim.space = {
        sunLevel = false, pulsarLevel = false, bStorm = false, bPDS = false,
        asteroidGenerator = { bRunning = false },
        currentPlanet = { tex = nil, x = 0, y = 0, w = 0, h = 0 },
        SwitchBackground = function(_, name)
            sim.decor.background = name
            return { tex = "texture:" .. name, x = 0, y = 0, w = 1280, h = 720 }
        end,
        SwitchPlanet = function(self, name)
            sim.decor.planet = name
            sim.decor.planetCalls = (sim.decor.planetCalls or 0) + 1
            self.currentPlanet = { tex = "texture:" .. name, x = 733, y = 41, w = 460, h = 460 }
            return { tex = "texture:" .. name, x = 733, y = 41, w = 460, h = 460 }
        end,
        UpdatePlanetImage = function(self)
            sim.decor.x, sim.decor.y = self.currentPlanet.x, self.currentPlanet.y
            sim.decor.refreshed = true
        end,
    }
    sim.decor = { background = nil, planet = nil, x = nil, y = nil, refreshed = false,
                  planetCalls = 0 }
    sim.powerManager = { currentPower = pair(0, 8) }
    sim.achievements = {}
    sim.customAchievements = {}
    sim.enemy = nil
    sim.shipList = { open = false, page = 0, variant = 0 }
    sim.cargo = {}
    sim.equipped = { weapon = {}, drone = {} }
    sim.slots = { weapon = 4, drone = 2 }
    sim.cargoCap = 999
    sim.overflow = {}
    sim.player.weaponSystem = setmetatable({}, {
        __index = function(_, key)
            if key == "weapons" then return vector(sim.equipped.weapon) end
            if key == "slot_count" then return sim.slots.weapon end
        end })
    sim.player.droneSystem = setmetatable({}, {
        __index = function(_, key)
            if key == "drones" then return vector(sim.equipped.drone) end
            if key == "slot_count" then return sim.slots.drone end
        end })
    sim.pursuit = 0
    sim.unlocked = {}
    sim.rarities = {}
    sim.gameLanguage = ""
    sim.hangarOpen = false
    sim.menuOpen = nil
    sim.subScreen = nil
    sim.pauseOpen = false
    sim.tutorial = false
    sim.dlc = true
    sim.meta = {}
    sim.durable = {}

    sim.net = { present = true, calls = {}, events = {}, connectResult = true, checked = {}, shipLock = true,
                last = { uri = "", slot = "" } }
    if _G.apNetCaptureResetForTesting then apNetCaptureResetForTesting() end
    sim.shiftDown, sim.ctrlDown, sim.layoutText, sim.capsOn = false, false, nil, false
    sim.net.client = {
        LastUri = function() return sim.net.last.uri end,
        LastSlot = function() return sim.net.last.slot end,
        Clipboard = function() return sim.clipboard or "" end,
        CaptureText = function(_, on)
            sim.net.capture, sim.net.typed = on == true, ""
        end,
        TakeText = function()
            local typed = sim.net.typed or ""
            sim.net.typed = ""
            return typed
        end,
        SetShopLock = function(_, name, locked)
            sim.net.shopLocks = sim.net.shopLocks or {}
            sim.net.shopLocks[name] = locked or nil
        end,
        ClearShopLocks = function() sim.net.shopLocks = {} end,
        SetShopLockTip = function(_, text) sim.net.shopLockTip = text end,
        Platform = function() return sim.platform or "windows" end,
        Say = function(_, text)
            sim.net.said = sim.net.said or {}
            sim.net.said[#sim.net.said + 1] = text
            return true
        end,
        Connect = function(_, uri, slot, password)
            sim.net.calls[#sim.net.calls + 1] =
                { "Connect", uri = uri, slot = slot, password = password }
            return sim.net.connectResult
        end,
        Disconnect = function() sim.net.calls[#sim.net.calls + 1] = { "Disconnect" } end,
        IsConnected = function() return sim.net.connected == true end,
        CheckedLocations = function()
            sim.net.calls[#sim.net.calls + 1] = { "CheckedLocations" }
            return vector(sim.net.checked or {})
        end,
        RequestProfileReset = function()
            sim.net.calls[#sim.net.calls + 1] = { "RequestProfileReset" }
            sim.net.resetRequested = true
            return sim.net.durableMemory ~= false
        end,
        ProfileResetRequested = function() return sim.net.resetRequested == true end,
        -- Off unless a test turns it on: the other tests play an older module, without save profiles.
        ProfileId = function() if sim.profiles.on then return sim.profiles.current end return nil end,
        ProfileIds = function()
            local ids = { sim.profiles.current }
            for _, id in ipairs(sim.profiles.ids) do
                if id ~= sim.profiles.current then ids[#ids + 1] = id end
            end
            return vector(ids)
        end,
        SwitchProfile = function(_, id)
            sim.net.calls[#sim.net.calls + 1] = { "SwitchProfile", id = id }
            sim.profiles.pending = id ~= sim.profiles.current and id or nil
            return true
        end,
        PendingProfile = function() return sim.profiles.pending or "" end,
        ArchiveProfile = function(_, id)
            if id == sim.profiles.current then return false end
            local kept = {}
            for _, other in ipairs(sim.profiles.ids) do
                if other ~= id then kept[#kept + 1] = other end
            end
            sim.profiles.ids = kept
            sim.profiles.archived[#sim.profiles.archived + 1] = id
            return true
        end,
        DescribeProfile = function(_, key, value)
            sim.profiles.details[sim.profiles.current .. "." .. key] = value
        end,
        ProfileDetail = function(_, id, key) return sim.profiles.details[id .. "." .. key] or "" end,
        RelaunchWhenClosed = function()
            sim.net.calls[#sim.net.calls + 1] = { "RelaunchWhenClosed" }
            return sim.net.relaunchPossible ~= false
        end,
        TakeEvents = function()
            local taken = sim.net.events
            sim.net.events = {}
            return vector(taken)
        end,
        SendCheck = function(_, name)
            sim.net.calls[#sim.net.calls + 1] = { "SendCheck", name = name }
            return true
        end,
        SetTags = function(_, tags)
            local list = {}
            for i = 0, tags:size() - 1 do list[#list + 1] = tags[i] end
            sim.net.calls[#sim.net.calls + 1] = { "SetTags", tags = list }
            return sim.net.connected == true
        end,
        HintLocation = function(_, name)
            sim.net.calls[#sim.net.calls + 1] = { "HintLocation", name = name }
            return sim.net.connected == true
        end,
        SetShipLock = function(_, on) sim.net.shipLock = on == true end,
        UnlockShip = function(_, name, silent)
            sim.net.calls[#sim.net.calls + 1] = { "UnlockShip", name = name, silent = silent }
            sim.net.allowedShip = name
            Hyperspace.CustomShipUnlocks.instance:UnlockShip(name, silent, true, false)
            sim.net.allowedShip = nil
            return sim.unlocked[name] == true
        end,
        LockShips = function(_, names)
            local locked = 0
            for i = 0, names:size() - 1 do
                local name = names[i]
                if name ~= "PLAYER_SHIP_HARD" and name ~= "PLAYER_SHIP_MVKESTREL" and sim.unlocked[name] then
                    sim.unlocked[name] = nil
                    locked = locked + 1
                end
            end
            sim.net.calls[#sim.net.calls + 1] = { "LockShips", count = locked }
            return locked
        end,
        AchievementStatus = function(_, name) return sim.achievements[name] or -1 end,
        UnlockAchievement = function(_, name) sim.achievements[name] = 0 return true end,
        HangarShip = function() return sim.hangarOpen and (sim.hangarShip or "PLAYER_SHIP_HARD") or "" end,
        HangarHover = function() return sim.hangarHover end,
        MenuWindowOpen = function() return sim.menuWindowOpen == true end,
        SwitchHangarShip = function(_, blueprint)
            if not sim.hangarOpen then return false end
            sim.hangarShip = blueprint
            return true
        end,
        SetGame = function(_, game) sim.net.game = game end,
        HideBeaconLabel = function(_, name, hidden)
            sim.hiddenBeacons = sim.hiddenBeacons or {}
            sim.hiddenBeacons[name] = hidden == true or nil
            return true
        end,
        ScoutLocations = function(_, names)
            sim.net.calls[#sim.net.calls + 1] = { "ScoutLocations", count = #names }
            return true
        end,
        SendGoal = function() sim.net.calls[#sim.net.calls + 1] = { "SendGoal" }; return true end,
        SendDeath = function(_, cause)
            sim.net.calls[#sim.net.calls + 1] = { "SendDeath", cause = cause }
            return true
        end,
        SendDeathTo = function(_, slot, cause)
            if sim.net.serverTooOld then return false end
            sim.net.calls[#sim.net.calls + 1] = { "SendDeathTo", slot = slot, cause = cause }
            return true
        end,
        TargetedDeathSupported = function() return not sim.net.serverTooOld end,
        CrewBoxes = function() return sim.crewBoxes or "" end,
        SendTrapTo = function(_, slot, name)
            sim.net.calls[#sim.net.calls + 1] = { "SendTrapTo", slot = slot, name = name }
            return true
        end,
        SendTrap = function(_, name)
            sim.net.calls[#sim.net.calls + 1] = { "SendTrap", name = name }
            return true
        end,
        AnnounceTrapLink = function(_, reply)
            sim.net.calls[#sim.net.calls + 1] = { "AnnounceTrapLink", reply = reply }
            return true
        end,
        EnergyDeposit = function(_, joules)
            sim.net.calls[#sim.net.calls + 1] = { "EnergyDeposit", joules = joules }
            return true
        end,
        EnergyRequest = function(_, joules)
            sim.net.calls[#sim.net.calls + 1] = { "EnergyRequest", joules = joules }
            return true
        end,
        RememberState = function(_, key, value)
            if not sim.net.durableMemory then error("no durable memory", 0) end
            sim.net.calls[#sim.net.calls + 1] = { "RememberState", key = key, value = value }
            sim.durable[key] = tostring(value)
        end,
        RecallState = function(_, key)
            if not sim.net.durableMemory then error("no durable memory", 0) end
            return sim.durable[key] or ""
        end,
    }
    sim.net.durableMemory = true
    sim.profiles = { current = "main", ids = { "main" }, details = {}, archived = {} }

    _G.Hyperspace = {
        version = "1.23.1-test",

        Resources = {
            CreateImagePrimitiveString = function(_, name)
                return { primitive = name }
            end,
            GetImageId = function(_, name)
                -- Like the game: a file it lacks gives one shared warning picture, not nil.
                if (sim.missingImages or {})[name] or name == "archipelago/no_such_image.png" then
                    sim.missingPicture = sim.missingPicture or { name = "missing", width = 25, height = 22 }
                    return sim.missingPicture
                end
                -- The game's pictures the dashboard cuts up have their own sizes.
                local size = ({
                    ["optionsUI_new.png"] = { 826, 450 }, ["optionsUI/info_achievements.png"] = { 293, 129 },
                    ["optionsUI/escape_main.png"] = { 162, 295 }, ["optionsUI/defaults_base.png"] = { 210, 54 },
                    ["statusUI/top_optionswrench_on.png"] = { 55, 55 },
                    ["statusUI/top_optionswrench_select2.png"] = { 55, 55 }, ["ap_button_icon.png"] = { 25, 26 }, ["dash_hex.png"] = { 1000, 608 },
                })[name] or { 460, 460 }
                return { name = name, width = size[1], height = size[2] }
            end,
        },

        ships = setmetatable({}, {
            __index = function(_, key)
                if key == "player" then return sim.player end
                if key == "enemy" then return sim.enemy end
                return nil
            end,
        }),

        metaVariables = setmetatable({}, {
            __index = function(_, key) return sim.meta[key] or 0 end,
            __newindex = function(_, key, value) sim.meta[key] = value end,
        }),

        playerVariables = setmetatable({}, {
            __index = function(_, key) return (sim.runVariables or {})[key] or 0 end,
            __newindex = function(_, key, value)
                sim.runVariables = sim.runVariables or {}
                sim.runVariables[key] = value
            end,
        }),

        vector_string = function() return vector({}) end,

        CrewFactory = {
            GetCloneReadyList = function(_, player)
                return vector(player and sim.cloneQueue or {})
            end,
        },

        App = {
            OnExit = function() sim.quitCalled = true end,
            menu = setmetatable({}, {
                __index = function(_, key)
                    if key == "shipBuilder" then return { bOpen = sim.hangarOpen == true } end
                    if key == "bOpen" then return sim.menuOpen == nil or sim.menuOpen == true end
                    -- Hyperspace's own library shows none of the home screen's windows to Lua.
                    if sim.officialLibrary and key ~= "bOpen" and key ~= "shipBuilder" then return nil end
                    if key == "bScoreScreen" then return sim.subScreen == "scores" end
                    if key == "bCreditScreen" then return sim.subScreen == "credits" end
                    if key == "bSelectSave" then return sim.subScreen == "sauvegardes" end
                    if key == "optionScreen" then
                        return { bOpen = sim.subScreen == "options" }
                    end
                    return nil
                end,
            }),
            world = setmetatable({}, {
                __index = function(_, key)
                    if key == "bStartedGame" then return sim.started end
                    if key == "starMap" then return sim.starMap end
                    if key == "space" then return sim.space end
                    return nil
                end,
            }),
            gui = setmetatable({
                equipScreen = {
                    AddToCargo = function(_, name)
                        if sim.weaponBlueprints[name] or sim.droneBlueprints[name]
                            or sim.augBlueprints[name] then
                            sim.cargo[#sim.cargo + 1] = name
                        end
                    end,
                    -- Like Hyperspace: the over capacity box's hidden pages come back with the cargo.
                    GetCargoHold = function()
                        local list = {}
                        for _, name in ipairs(sim.cargo) do list[#list + 1] = name end
                        for index = 2, #(sim.overflow or {}) do list[#list + 1] = sim.overflow[index] end
                        return vector(list)
                    end,
                    AddWeapon = function(_, bp, _, forceCargo)
                        if bp == nil or bp.name == "" then return end
                        if not forceCargo and #sim.equipped.weapon < sim.slots.weapon then
                            sim.equipped.weapon[#sim.equipped.weapon + 1] = bp.name
                        elseif #sim.cargo < sim.cargoCap then
                            sim.cargo[#sim.cargo + 1] = bp.name
                        else
                            sim.overflow[#sim.overflow + 1] = bp.name
                        end
                    end,
                    AddDrone = function(_, bp, _, forceCargo)
                        if bp == nil or bp.name == "" then return end
                        if not forceCargo and #sim.equipped.drone < sim.slots.drone then
                            sim.equipped.drone[#sim.equipped.drone + 1] = bp.name
                        elseif #sim.cargo < sim.cargoCap then
                            sim.cargo[#sim.cargo + 1] = bp.name
                        else
                            sim.overflow[#sim.overflow + 1] = bp.name
                        end
                    end,
                },
            }, {
                __index = function(_, key)
                    if key == "menu_pause" then return sim.pauseOpen == true end
                    if key == "choiceBoxOpen" then return sim.choiceBoxShown == true end
                    if key == "choiceBox" then return sim.choiceBox end
                    return nil
                end,
            }),
        },

        Damage = function()
            return {
                iDamage = 0, iShieldPiercing = 0, fireChance = 0, breachChance = 0,
                stunChance = 0, iIonDamage = 0, iSystemDamage = 0, iPersDamage = 0,
                bHullBuster = false, ownerId = -1, selfId = -1, bLockdown = false,
                crystalShard = false, bFriendlyFire = true, iStun = 0,
            }
        end,

        Blueprints = {
            GetWeaponBlueprint = function(_, name)
                return sim.blueprintOrEmpty(name, sim.weaponBlueprints)
            end,
            GetDroneBlueprint = function(_, name)
                return sim.blueprintOrEmpty(name, sim.droneBlueprints)
            end,
            GetAugmentBlueprint = function(_, name)
                return sim.blueprintOrEmpty(name, sim.augBlueprints)
            end,
        },

        PrintHelper = {
            GetInstance = function()
                sim.printHelper = sim.printHelper or {}
                return sim.printHelper
            end,
        },

        Global = {
            GetInstance = function()
                return {
                    GetTextLibrary = function()
                        return {
                            -- Like the game: an unknown key comes back as a message, not empty.
                            GetText = function(_, key)
                                return sim.gameTexts[key] or ("Could not find: " .. tostring(key))
                            end,
                        }
                    end,
                    GetBlueprints = function()
                        return {
                            GetShipBlueprint = function(_, name, sector)
                                sim.shipBlueprintSector = sector
                                local displayName = sim.shipNames[name]
                                if displayName == nil then return nil end
                                return {
                                    blueprintName = name,
                                    imgFile = name:lower(),
                                    name = { GetText = function() return displayName end },
                                    shipClass = { GetText = function() return (sim.shipClasses or {})[name] or "" end },
                                    defaultCrew = vector((sim.shipCrews or {})[name] or {}),
                                }
                            end,
                            GetCrewBlueprint = function(_, race)
                                local title = (sim.crewTitles or {})[race]
                                if title == nil then return nil end
                                return { desc = { title = { GetText = function() return title end } } }
                            end,
                        }
                    end,
                }
            end,
        },

        CustomShipSelect = {
            GetInstance = function()
                return {
                    -- systemLimit counts against sim.mainSystemsUsed: the ship's own systems are not modelled.
                    GetDefinition = function()
                        return { systemLimit = sim.systemLimit and (sim.systemLimit - (sim.mainSystemsUsed or 0))
                            or 8 }
                    end,
                    IsOpen = function() return sim.shipList.open end,
                    FirstPage = function() return sim.shipList.page == 0 end,
                    shipSelect = { currentType = sim.shipList.variant },
                }
            end,
        },

        CustomShipUnlocks = {
            instance = {
                -- Like the module's lock: anything but the ship the mod asked for is refused and reported.
                UnlockShip = function(_, name)
                    if sim.net.shipLock and sim.net.allowedShip ~= name then
                        sim.netEvent("unlock_denied", { name = name })
                        return
                    end
                    sim.unlocked[name] = true
                end,
                GetShipUnlocked = function(_, name) return sim.unlocked[name] == true end,
                GetCustomShipUnlocked = function(_, name, variant)
                    local suffixe = ({ [0] = "", [1] = "_2", [2] = "_3" })[variant or 0] or ""
                    return sim.unlocked[name .. suffixe] == true
                end,
            },
        },

        Tutorial = setmetatable({}, {
            __index = function(_, key)
                if key == "bRunning" then return sim.tutorial == true end
                return nil
            end,
        }),

        ShipSystem = {
            -- The game's ids; the fake's own systems use their name as type, which comes back unchanged.
            SystemIdToName = function(id)
                local names = { [0] = "shields", "engines", "oxygen", "weapons", "drones", "medbay", "pilot",
                                "sensors", "doors", "teleporter", "cloaking", "artillery", "battery", "clonebay",
                                "mind", "hacking" }
                return type(id) == "number" and names[id] or tostring(id)
            end,
            NameToSystemId = function(name) return name end,
        },

        Settings = setmetatable({}, {
            __index = function(_, key)
                if key == "language" then return sim.gameLanguage end
                if key == "languageSet" then return sim.gameLanguage ~= "" end
                if key == "difficulty" then return sim.difficulty or 0 end
                if key == "bDlcEnabled" then return sim.dlc ~= false end
                if key == "openedList" then return sim.openedList or 2 end
                return nil
            end,
        }),

        Archipelago = setmetatable({}, {
            __index = function(_, key)
                if key ~= "Instance" then return nil end
                return function()
                    if not sim.net.present then return nil end
                    return sim.net.client
                end
            end,
        }),

        PowerManager = {
            GetPowerManager = function(shipId)
                if shipId ~= 0 then return nil end
                return sim.powerManager
            end,
        },
        CustomAchievementTracker = {
            instance = {
                -- Hyperspace's tracker only holds the achievements mods add, never FTL's own.
                GetAchievementStatus = function(_, name)
                    return sim.customAchievements[name] or -1
                end,
                SetAchievement = function(_, name)
                    sim.customAchievements[name] = 0
                end,
            },
        },
        TextString = function() return { data = "", isLiteral = false } end,
        CustomEventsParser = { GetInstance = function()
            return { LoadEvent = function(_, _, name)
                sim.loadedEvents = sim.loadedEvents or {}
                sim.loadedEvents[#sim.loadedEvents + 1] = name
            end }
        end },
    }

    sim.gameTexts = {
        system_shields_title = "Shields",
        system_engines_title = "Engines",
        system_oxygen_title = "Oxygen",
        system_medbay_title = "Medbay",
        system_clonebay_title = "Clone Bay",
        system_weapons_title = "Weapon Control",
        system_drones_title = "Drone Control",
        system_teleporter_title = "Crew Teleporter",
        system_cloaking_title = "Cloaking",
        system_pilot_title = "Piloting",
        system_sensors_title = "Sensors",
        system_doors_title = "Door System",
        system_hacking_title = "Hacking",
        system_mind_title = "Mind Control",
        system_battery_title = "Backup Battery",
        weapon_ARTILLERY_FED_title = "Artillery Beam",
        ACH_SECTOR_5_name = "Just Getting Started",
    }
    -- From Hyperspace.ftl, not from the game: apart from the table checked against ftl.dat.
    sim.gameTexts.confirm_report_crash = "A Hyperspace mod crash was detected."

    sim.shipNames = {
        PLAYER_SHIP_HARD = "The Kestrel",
        PLAYER_SHIP_HARD_2 = "Red-Tail",
        PLAYER_SHIP_ROCK = "Bulwark",
        PLAYER_SHIP_ROCK_2 = "Shivan",
        PLAYER_SHIP_MANTIS = "The Gila Monster",
        PLAYER_SHIP_STEALTH_2 = "DA-SR 12",
        PLAYER_SHIP_CIRCLE_2 = "The Vortex",
    }
    sim.shipClasses = {}

    sim.starMap = {
        worldLevel = 0.0,
        currentLoc = sim.makeLocation(),
        currentSector = { description = { type = "CIVILIAN_SECTOR", name = { GetText = function() return "Civilian" end } } },
        ModifyPursuit = function(_, n) sim.pursuit = sim.pursuit + n end,
    }
end

sim.weaponBlueprints = {
    LASER_BURST_3 = 5, BEAM_2 = 4, MISSILES_2 = 3,
    AP_GIFT_1 = 0, AP_GIFT_2 = 0, AP_GIFT_3 = 0, AP_GIFT_4 = 0, AP_GIFT_5 = 0, AP_GIFT_6 = 0,
    AP_GIFT_7 = 0, AP_GIFT_8 = 0, AP_GIFT_9 = 0, AP_GIFT_10 = 0, AP_GIFT_11 = 0, AP_GIFT_12 = 0,
}

function sim.buy(blueprintName)
    sim.player._weapons[#sim.player._weapons + 1] = { blueprint = { name = blueprintName } }
end

function sim.sign(blueprintName)
    sim.player._augments[#sim.player._augments + 1] = blueprintName
end
sim.droneBlueprints = { DEFENSE_1 = 3, COMBAT_1 = 2 }
sim.augBlueprints = {
    ENERGY_SHIELD = 5, SCRAP_COLLECTOR = 3,
    AP_DEAL_1 = 0, AP_DEAL_2 = 0, AP_DEAL_3 = 0, AP_DEAL_4 = 0, AP_DEAL_5 = 0, AP_DEAL_6 = 0,
}

function sim.delivered()
    return #sim.cargo + #sim.equipped.weapon + #sim.equipped.drone
end

function sim.blueprintOrEmpty(name, family)
    if family[name] == nil then
        return { name = "", type = -1, desc = { rarity = 0, baseRarity = 0, locked = false, title = "" } }
    end
    local bp = { name = name, type = 0, desc = sim.rarityFor(name, family[name]), droneImage = name:lower() }
    for key, value in pairs((sim.blueprintStats or {})[name] or {}) do
        bp[key] = value
    end
    return bp
end

local function textString(value, literal)
    return { data = value, isLiteral = literal ~= false,
             GetText = function(self) return self.isLiteral and self.data or "" end }
end

sim.textString = textString

local descCache = {}
function sim.rarityFor(name, base)
    if descCache[name] == nil then
        descCache[name] = {
            rarity = base, baseRarity = base, locked = false, cost = 50,
            title = textString(name), shortTitle = textString(name),
            description = textString(""), tooltip = textString(""), tip = textString(""),
        }
    end
    return descCache[name]
end

function sim.resetBlueprints()
    descCache = {}
end

-- What FTL does on every new map, then the sector's own rarity list on top.
function sim.newSectorRarities(sectorList)
    for _, desc in pairs(descCache) do
        desc.rarity = desc.baseRarity
    end
    for name, rarity in pairs(sectorList or {}) do
        if descCache[name] ~= nil then
            descCache[name].rarity = rarity
        end
    end
    sim.starMap.worldLevel = sim.starMap.worldLevel + 1
end

_G.Defines = {
    InternalEvents = {
        ON_TICK = "ON_TICK", MAIN_MENU = "MAIN_MENU", JUMP_ARRIVE = "JUMP_ARRIVE",
        JUMP_LEAVE = "JUMP_LEAVE", ON_KEY_DOWN = "ON_KEY_DOWN",
        CONSTRUCT_SHIP_SYSTEM = "CONSTRUCT_SHIP_SYSTEM", CREW_LOOP = "CREW_LOOP",
        PRE_CREATE_CHOICEBOX = "PRE_CREATE_CHOICEBOX",
        POST_CREATE_CHOICEBOX = "POST_CREATE_CHOICEBOX",
        ON_KEY_UP = "ON_KEY_UP",
        ON_MOUSE_L_BUTTON_DOWN = "ON_MOUSE_L_BUTTON_DOWN",
        ON_MOUSE_L_BUTTON_UP = "ON_MOUSE_L_BUTTON_UP",
        ON_MOUSE_R_BUTTON_DOWN = "ON_MOUSE_R_BUTTON_DOWN",
        ON_MOUSE_R_BUTTON_UP = "ON_MOUSE_R_BUTTON_UP",
        GUI_MOUSE_MOVE = "GUI_MOUSE_MOVE",
        ON_MOUSE_SCROLL = "ON_MOUSE_SCROLL",
        DAMAGE_AREA_HIT = "DAMAGE_AREA_HIT",
        WEAPON_STATBOX = "WEAPON_STATBOX", WEAPON_DESCBOX = "WEAPON_DESCBOX",
    },
    RenderEvents = { MAIN_MENU = "MAIN_MENU", GUI_CONTAINER = "GUI_CONTAINER", TABBED_WINDOW = "TABBED_WINDOW",
                     SHIP_STATUS = "SHIP_STATUS", SHIP_FLOOR = "SHIP_FLOOR" },
    Chain = { CONTINUE = 0, PREEMPT = 1, HALT = 2 },
    SDL = setmetatable({
        KEY_BACKSPACE = 8, KEY_TAB = 9, KEY_RETURN = 13, KEY_ESCAPE = 27, KEY_SPACE = 32,
        KEY_MINUS = 45, KEY_PERIOD = 46, KEY_SLASH = 47, KEY_COLON = 58, KEY_SEMICOLON = 59,
        KEY_KP0 = 256, KEY_KP9 = 265, KEY_KP_PERIOD = 266, KEY_KP_MINUS = 269,
        KEY_KP_ENTER = 271, KEY_UP = 273, KEY_DOWN = 274, KEY_RIGHT = 275, KEY_LEFT = 276,
        KEY_RSHIFT = 303, KEY_LSHIFT = 304, KEY_CAPSLOCK = 301,
    }, {
        __index = function(t, key)
            local letter = key:match("^KEY_(%l)$")
            if letter then return string.byte(letter) end
            local digit = key:match("^KEY_(%d)$")
            if digit then return string.byte(digit) end
            local f = key:match("^KEY_F(%d+)$")
            if f then return 281 + tonumber(f) end
            return key
        end,
    }),
}

sim.drawn = {}
sim.draws = {}
sim.rects = {}
sim.outlines = {}
sim.circles = {}
sim.images = {}

local function noteDraw(size, x, y, text)
    sim.drawn[#sim.drawn + 1] = tostring(text)
    sim.draws[#sim.draws + 1] = {
        size = tonumber(size) or 0,
        x = tonumber(x) or 0,
        y = tonumber(y) or 0,
        text = tostring(text),
        color = sim.lastColor,
    }
    return { x = #tostring(text) * 6, y = 12 }
end

_G.Graphics = {
    freetype = {
        easy_print = function(size, x, y, text)
            return noteDraw(size, x, y, text)
        end,
        easy_printAutoNewlines = function(size, x, y, lineLength, text)
            local drawing = noteDraw(size, x, y, text)
            sim.draws[#sim.draws].maxWidth = tonumber(lineLength) or 0
            return drawing
        end,
        easy_printAutoShrink = function(size, x, y, maxWidth, _, text)
            noteDraw(size, x, y, text)
            sim.draws[#sim.draws].maxWidth = tonumber(maxWidth) or 0
        end,
        easy_printNewlinesCentered = function(size, x, y, _, text)
            local drawing = noteDraw(size, x, y, text)
            sim.draws[#sim.draws].centered = true
            return drawing
        end,
        easy_printCenter = function(size, x, y, text)
            local drawing = noteDraw(size, x, y, text)
            sim.draws[#sim.draws].centered = true
            return drawing
        end,
        -- The wrapped text's size, word by word, as FTL breaks it: one line is the font's number in pixels.
        easy_measurePrintLines = function(size, _, _, lineLength, text)
            local measure = Graphics.freetype.easy_measureWidth
            local lines, current, widest = 1, "", 0
            for word in tostring(text):gmatch("%S+") do
                local tried = current == "" and word or (current .. " " .. word)
                if current ~= "" and measure(size, tried) > lineLength then
                    widest = math.max(widest, measure(size, current))
                    lines, current = lines + 1, word
                else
                    current = tried
                end
            end
            widest = math.max(widest, measure(size, current))
            return { x = widest, y = lines * (tonumber(size) or 10) }
        end,
        easy_measureWidth = function(size, text)
            -- FTL's outlined button fonts are 14 and 19 pixels a letter, not half their number.
            local perLetter = ({ [61] = 7, [62] = 14, [63] = 19 })[tonumber(size)]
            return #tostring(text) * (perLetter or math.max(4, math.floor((tonumber(size) or 10) / 2)))
        end,
    },
    GL_Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end,
    CSurface = {
        GL_BlitPixelImage = function(texture, x, y, w, h, _, _, _)
            sim.images[#sim.images + 1] = { texture = texture, x = x, y = y, w = w, h = h }
            return true
        end,
        GL_BlitImage = function(texture, x, y, w, h, _, _, _)
            sim.images[#sim.images + 1] = { texture = texture, x = x, y = y, w = w, h = h }
            return true
        end,
        GL_BlitImagePartial = function(texture, x, y, w, h, u1, u2, v1, v2, alpha, color)
            sim.images[#sim.images + 1] = { texture = texture, x = x, y = y, w = w, h = h,
                                            part = { u1, u2, v1, v2 }, alpha = alpha, color = color }
            return true
        end,
        GL_DrawRect = function(x, y, w, h, color)
            sim.rects[#sim.rects + 1] = { x = x, y = y, w = w, h = h, color = color }
            return true
        end,
        GL_DrawRectOutline = function(x, y, w, h, color, thickness)
            sim.outlines[#sim.outlines + 1] = { x = x, y = y, w = w, h = h, color = color, thickness = thickness }
            return true
        end,
        GL_DrawCircle = function(x, y, radius, color)
            sim.circles[#sim.circles + 1] = { x = x, y = y, radius = radius, color = color }
            return true
        end,
        GL_PushMatrix = function() return 0 end,
        GL_PopMatrix = function() return 0 end,
        GL_Translate = function() return true end,
        GL_Rotate = function() end,
        GL_SetColor = function(color) sim.lastColor = color; return true end,
    },
}

-- A text drawn over several lines: its lines, one after the other, make the whole of it.
function sim.drawnParagraph(value)
    -- Under Multiverse, font 10 writes accented letters plain.
    if _G.apUi and apUi.glyphs and _G.apGameName == "FTL Multiverse" then value = apUi.glyphs(10, value) end
    local words = {}
    for word in tostring(value):gmatch("%S+") do words[#words + 1] = word end
    local wanted = table.concat(words, " ")
    for first = 1, #sim.drawn do
        local joined = sim.drawn[first]
        for last = first, #sim.drawn do
            if last > first then joined = joined .. " " .. sim.drawn[last] end
            if joined == wanted then return true end
            if #joined >= #wanted then break end
        end
    end
    return false
end

function sim.drawnText(fragment)
    local plain = (_G.apUi and apUi.glyphs and _G.apGameName == "FTL Multiverse") and apUi.glyphs(10, fragment) or nil
    -- Window titles are written in capitals, on the game's tabs (an id in lower case is never a title).
    local upper = (_G.apUi and apUi.upper and fragment:find("%u")) and apUi.upper(fragment) or nil
    for _, line in ipairs(sim.drawn) do
        if line:find(fragment, 1, true) or (plain and line:find(plain, 1, true))
            or (upper and line == apUi.upper(line) and line:find(upper, 1, true)) then return true end
    end
    return false
end

-- The systems page tells one system at a time, the one chosen: what it says of it.
function sim.systemStatus(id)
    apDashboardSystemForTesting(id)
    sim.renderGui()
    local name = apUi.upper(_G.apSystemLabel and apSystemLabel(id) or id)
    for index, line in ipairs(sim.drawn) do
        if line == name then return sim.drawn[index + 1], sim.drawn[index + 2] end
    end
    return nil
end

local function replayRender(id, ...)
    sim.drawn = {}
    sim.draws = {}
    sim.rects = {}
    sim.images = {}
    sim.outlines = {}
    sim.circles = {}
    for _, handlers in ipairs(sim.renderHandlers[id] or {}) do
        if handlers.after then
            pcall(handlers.after, ...)
        end
    end
end

function sim.renderGui()
    replayRender("GUI_CONTAINER")
end

-- The floor of one ship (0 the player's, 1 the enemy's), drawn before its crew.
function sim.renderShipFloor(shipId)
    replayRender("SHIP_FLOOR", { iShipId = shipId }, false)
end

function sim.renderMenu()
    -- Drawing the menu means the run is over, unless the test closed the menu itself.
    if sim.menuOpen == "closed by the run" then
        sim.menuOpen = nil
    end
    replayRender("MAIN_MENU")
end

-- The ship screens window (upgrades, crew, equipment), drawn with the name of its current tab.
function sim.renderTab(name)
    for _, handlers in ipairs(sim.renderHandlers.TABBED_WINDOW or {}) do
        if handlers.after then
            pcall(handlers.after, name)
        end
    end
end

_G.script = {
    -- Like Hyperspace: higher priority first, then the order of registration.
    on_internal_event = function(id, fn, priority)
        priority = priority or 0
        sim.handlers[id] = sim.handlers[id] or {}
        sim.handlerPriority = sim.handlerPriority or {}
        sim.handlerPriority[id] = sim.handlerPriority[id] or {}
        local list, priorities = sim.handlers[id], sim.handlerPriority[id]
        local at = #list + 1
        for index = 1, #list do
            if (priorities[index] or 0) < priority then
                at = index
                break
            end
        end
        table.insert(list, at, fn)
        table.insert(priorities, at, priority)
    end,
    on_init = function(fn) table.insert(sim.initHandlers, fn) end,
    on_load = function(fn) table.insert(sim.loadHandlers, fn) end,
    on_game_event = function(name, _, fn)
        sim.gameEventHandlers[name] = sim.gameEventHandlers[name] or {}
        table.insert(sim.gameEventHandlers[name], fn)
    end,
    on_render_event = function(id, before, after)
        sim.renderHandlers[id] = sim.renderHandlers[id] or {}
        local list = sim.renderHandlers[id]
        list[#list + 1] = { before = before, after = after }
    end,
}

_G.log = function(message)
    sim.log[#sim.log + 1] = tostring(message)
end

sim.everShown = {}

local realPrint = print
_G.print = function(message)
    sim.screen[#sim.screen + 1] = tostring(message)
    sim.everShown[#sim.everShown + 1] = tostring(message)
    sim.log[#sim.log + 1] = "[print] " .. tostring(message)
end
sim.realPrint = realPrint

function fire(id, ...)
    for _, fn in ipairs(sim.handlers[id] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then
            sim.log[#sim.log + 1] = "[HARNESS] error in " .. id .. ": " .. tostring(err)
            sim.errors = (sim.errors or 0) + 1
        end
    end
end

-- Fires like the game: the first handler that preempts stops the event, and the caller sees it.
function sim.fireForTesting(id, ...)
    for _, fn in ipairs(sim.handlers[id] or {}) do
        local ok, chain = pcall(fn, ...)
        if ok and chain == Defines.Chain.PREEMPT then
            return chain
        end
    end
    return Defines.Chain.CONTINUE
end

local function watchResources()
    local player = sim.player
    if player == nil or player._noteNegative == nil then
        return
    end
    player._noteNegative("fuel", player.fuel_count or 0)
    player._noteNegative("hull", player.ship and player.ship.hullIntegrity
        and player.ship.hullIntegrity.first or 0)
end

function sim.tick(count)
    for _ = 1, (count or 1) do
        sim.ticks = sim.ticks + 1
        fire("ON_TICK")
    end
    watchResources()
end

function sim.constructSystem(name, shipId, cost)
    local system = makeSystem(name, 1, 3, 0, shipId or 0)
    system.iSystemType = name
    -- Hyperspace fires this from the base constructor, before the level fields exist.
    system.maxLevel = nil
    fire("CONSTRUCT_SHIP_SYSTEM", system)
    system.maxLevel = 3
    system.bpCost = cost or 0
    return system
end

function sim.setStore(hasStore)
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.event = { store = hasStore and true or false }
end

function sim.openChoiceBox(eventName, choiceCount, stuff)
    local choices = {}
    for index = 1, (choiceCount or 2) do
        choices[index] = { text = { data = "choice " .. index, isLiteral = false } }
    end
    local event = {
        eventName = eventName,
        text = { data = tostring(eventName), isLiteral = false },
        GetChoices = function() return vector(choices) end,
        stuff = stuff,
    }
    fire("PRE_CREATE_CHOICEBOX", event)

    local view = { text = event.text.data, choices = {} }
    for index = 1, #choices do
        view.choices[index] = { text = choices[index].text.data,
                                literal = choices[index].text.isLiteral }
    end
    return view
end

-- A choice box as FTL builds it: types are the choices' types (0 plain, 1 greyed out, 2 blue). The next box is
-- created before the one picked from is cleared, as in the game.
function sim.showChoices(eventName, types)
    local event = { eventName = eventName, text = { data = tostring(eventName), isLiteral = false },
                    GetChoices = function() return vector({}) end }
    fire("PRE_CREATE_CHOICEBOX", event)
    local choices = {}
    for index, kind in ipairs(types) do
        choices[index] = { type = kind, text = "choice " .. index }
    end
    sim.choiceBox = { choices = vector(choices), selectedChoice = -1, potentialChoice = -1 }
    sim.choiceBoxShown = true
    fire("POST_CREATE_CHOICEBOX", sim.choiceBox, event)
end

-- Picks a choice (0-based, like FTL), then shows the next box or closes.
-- FTL leaves selectedChoice at -1 when the next box is made: a click is seen through the hovered choice.
-- A box is on screen for at least a frame before the player can pick from it.
local function frameOnScreen()
    if sim.choiceBoxShown then sim.tick(1) end
end

function sim.pickChoice(index, nextEvent, nextTypes)
    frameOnScreen()
    sim.choiceBox.potentialChoice = index
    if nextEvent ~= nil then
        sim.showChoices(nextEvent, nextTypes or { 0 })
    else
        sim.choiceBoxShown = false
    end
end

-- A number key picks a choice with nothing hovered.
-- keyCode: the code the keyboard layout gives (an AZERTY "3" is 34), 49 + index by default.
function sim.pickChoiceByKey(index, nextEvent, nextTypes, keyCode)
    frameOnScreen()
    sim.choiceBox.potentialChoice = -1
    sim.keyDown(keyCode or (49 + index))
    if nextEvent ~= nil then
        sim.showChoices(nextEvent, nextTypes or { 0 })
    else
        sim.choiceBoxShown = false
    end
end

function sim.mainMenu()
    fire("MAIN_MENU")
end

function sim.earnAchievement(name, difficulty)
    sim.achievements[name] = difficulty or 0
end

function sim.earnCustomAchievement(name, difficulty)
    sim.customAchievements[name] = difficulty or 0
end

function sim.startRun(newGame)
    sim.started = true
    sim.menuOpen = "closed by the run"
    if newGame ~= false then
        sim.runVariables = {}
    end
    for _, fn in ipairs(sim.initHandlers) do
        local ok, err = pcall(fn, newGame ~= false)
        if not ok then
            sim.log[#sim.log + 1] = "[HARNESS] error in on_init: " .. tostring(err)
            sim.errors = (sim.errors or 0) + 1
        end
    end
    -- Multiverse's own start event follows a new run, unless the test plays it itself.
    if newGame ~= false and _G.apStartWipeEvent and not sim.holdStartEvent then
        sim.gameEvent(_G.apStartWipeEvent)
    end
end

function sim.jumpArrive(shipManager)
    fire("JUMP_ARRIVE", shipManager or sim.player)
end

function sim.gameEvent(name)
    for _, fn in ipairs(sim.gameEventHandlers[name] or {}) do
        pcall(fn)
    end
end

-- A key also types its character, as on a US keyboard, when the module captures text (FTL reads it with the
-- player's layout; a test of another layout sets sim.net.typed itself and sim.layoutText = false). The text
-- is there before the key's own event, which takes it.
local US_SHIFTED = {
    ["1"] = "!", ["2"] = "@", ["3"] = "#", ["4"] = "$", ["5"] = "%", ["6"] = "^", ["7"] = "&", ["8"] = "*",
    ["9"] = "(", ["0"] = ")", ["-"] = "_", ["="] = "+", ["["] = "{", ["]"] = "}", [";"] = ":", ["'"] = '"',
    [","] = "<", ["."] = ">", ["/"] = "?", ["`"] = "~", ["\\"] = "|",
}
local KEYPAD = { [266] = ".", [267] = "/", [268] = "*", [269] = "-", [270] = "+" }

local function typedBy(key)
    key = tonumber(key)
    if key == nil then return nil end
    if key >= 256 and key <= 265 then return tostring(key - 256) end
    if KEYPAD[key] then return KEYPAD[key] end
    if key < 32 or key > 126 then return nil end
    local c = string.char(key)
    -- Caps Lock, like the system, turns letters only.
    if c:match("%l") and (sim.shiftDown ~= (sim.capsOn == true)) then return c:upper() end
    if not sim.shiftDown then return c end
    return US_SHIFTED[c] or c
end

function sim.keyDown(key)
    if key == 303 or key == 304 then sim.shiftDown = true end
    if key == 301 then sim.capsOn = not sim.capsOn end
    if sim.net and sim.net.capture and sim.layoutText ~= false and not sim.ctrlDown then
        local c = typedBy(key)
        if c then sim.net.typed = (sim.net.typed or "") .. c end
    end
    if key == Defines.SDL.KEY_LCTRL or key == Defines.SDL.KEY_RCTRL then sim.ctrlDown = true end
    fire("ON_KEY_DOWN", key)
end

function sim.keyUp(key)
    if key == 303 or key == 304 then sim.shiftDown = false end
    if key == Defines.SDL.KEY_LCTRL or key == Defines.SDL.KEY_RCTRL then sim.ctrlDown = false end
    fire("ON_KEY_UP", key)
end

function sim.click(x, y)
    fire("ON_MOUSE_L_BUTTON_DOWN", x, y)
end

function sim.scroll(direction)
    fire("ON_MOUSE_SCROLL", direction)
end

function sim.type(text)
    for index = 1, #text do
        local c = text:sub(index, index)
        local isUpper = c:match("%u") ~= nil
        if isUpper then
            sim.keyDown(304)
            sim.keyDown(string.byte(c:lower()))
            sim.keyUp(304)
        else
            sim.keyDown(string.byte(c))
        end
    end
end

function sim.netEvent(kind, fields)
    local event = { kind = kind, name = "", sender = "", extra = "", other = "", index = -1, value = 0 }
    for key, value in pairs(fields or {}) do
        event[key] = value
    end
    sim.net.events[#sim.net.events + 1] = event
end

function sim.netCalls(name)
    local count = 0
    for _, call in ipairs(sim.net.calls) do
        if call[1] == name then count = count + 1 end
    end
    return count
end

function sim.logged(fragment)
    for _, line in ipairs(sim.log) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end

function sim.shown(fragment)
    for _, line in ipairs(sim.screen) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end

function sim.clearLog()
    sim.log = {}
    sim.screen = {}
end

function sim.reset()
    if _G.apQuitDelayForTesting then apQuitDelayForTesting(0) end
    sim.clearLog()
    sim.resetBlueprints()
    sim.started = false
    sim.holdStartEvent = nil
    sim.ticks = 0
    sim.errors = 0
    resetWorld()
end

resetWorld()
sim.errors = 0
