local TAG = "[AP-contract] "

local function contractLog(message)
    log(TAG .. message)
end

local AP_CONTRACT_MIN = 1
local AP_CONTRACT_MAX = 3

_G.apContractRange = { min = AP_CONTRACT_MIN, max = AP_CONTRACT_MAX }

local state = {
    connected = false,
    contract = nil,
    refusal = nil,
    unknownItems = 0,
    unknownKinds = {},
    itemDescriptors = {},
}

_G.apContractState = state

local function missingKinds(kinds)
    local missing = {}
    for _, kind in ipairs(kinds or {}) do
        if not (_G.apSupportedKinds or {})[kind] then
            missing[#missing + 1] = kind
        end
    end
    return missing
end

-- The apworld that made the seed and this mod should be the same release: a seed made with an older apworld
-- (a wrong one left in the launcher) still loads, but options may not mean the same. Said once per seed.
-- Older seeds do not send their version: nothing is said.
local versionWarned = nil
-- Kept for the home card and the TAB: a message alone scrolled away unseen under the home card (Alfred).
local versionMismatch = nil

local function versionCore(text)
    return tostring(text or ""):match("^(%d+%.%d+%.%d+)")
end

function warnVersion(worldVersion)
    local seedCore, modCore = versionCore(worldVersion), versionCore(_G.apModVersion)
    if seedCore == nil or modCore == nil or seedCore == modCore then
        versionMismatch = nil
        return false
    end
    versionMismatch = { seed = seedCore, mod = modCore }
    local key = tostring(state.seedName) .. "|" .. seedCore
    if versionWarned == key then
        return true
    end
    versionWarned = key
    contractLog("seed made with apworld " .. tostring(worldVersion) .. ", mod " .. tostring(_G.apModVersion))
    if _G.apNotifyWarning then
        _G.apNotifyWarning(apT("contract.version_mismatch", { seed = seedCore, mod = modCore }))
    end
    return true
end

-- The warning line while the connected seed comes from another apworld version, else nil.
function apVersionMismatch()
    if versionMismatch == nil or not state.connected then
        return nil
    end
    return { seed = versionMismatch.seed, mod = versionMismatch.mod }
end

function apVersionMismatchText()
    local versions = apVersionMismatch()
    return versions and apT("contract.version_mismatch", versions) or nil
end

local function refuse(reason)
    state.refusal = reason
    state.connected = false
    contractLog("SEED REFUSED: " .. reason)
    state.refusalToast = apT("contract.refused", { reason = reason })
    if _G.apNotifyStatus then
        _G.apNotifyStatus(state.refusalToast)
    end
    return false
end

local function seedsDifferent(before, after)
    if before == nil then
        return false
    end
    if before.hash ~= nil and after.hash ~= nil and before.hash ~= after.hash then
        return true
    end
    if before.slot ~= nil and after.slot ~= nil and before.slot ~= after.slot then
        return true
    end
    return false
end

local function seedIdentity(slotData, slotName)
    local hash = slotData.seed_hash or slotData.seed_name
    local slot = slotName
    if slot == "" then slot = nil end
    return { hash = hash and tostring(hash) or nil, slot = slot and tostring(slot) or nil }
end

function apApplySlotData(slotData, slotName, solo)
    if type(slotData) ~= "table" then
        return refuse(apT("contract.reason.nodata"))
    end

    local identity = seedIdentity(slotData, slotName)

    local onServer = _G.apNetConnected and _G.apNetConnected()
    if onServer or solo then
        local stored = _G.apNetSeedTag and _G.apNetSeedTag() or 0
        local incoming = apSeedFingerprint(identity)
        contractLog(string.format("seed fingerprint: stored %d, incoming %d, hash %s",
            stored, incoming, tostring(identity.hash)))
        -- With save profiles, a save that already belongs to a seed asks on any other seed, progress or not:
        -- the answer gives that seed its own save. Without them, only a profile with ships has something to lose.
        local bound = _G.apSavesSupported ~= nil and apSavesSupported() and stored ~= 0
        -- Two slots of one seed share its fingerprint, but not their progress: each has its own save.
        local otherSlot = incoming == stored and _G.apSavesOtherSlot ~= nil and apSavesOtherSlot(identity.slot)
        if otherSlot or (incoming ~= stored
            and (bound or (_G.apProfileHasShips and _G.apProfileHasShips(slotData.all_layouts)))) then
            state.seedChangedWithUnlocks = true
            state.seedChangeReason = stored == 0 and "foreign" or "seedchange"
            state.refusedFingerprint = incoming
            state.refusedSlot = identity.slot
            if onServer and _G.apNetDisconnect then pcall(_G.apNetDisconnect) end
            if state.seedChangeReason == "foreign" then
                return refuse(apT("contract.reason.foreign"))
            end
            return refuse(apT("contract.reason.seedchange"))
        end
    end

    -- After a disconnect the seed is unloaded, but its items are still in memory: compare with it too.
    local before = state.identity or state.lastIdentity
    if seedsDifferent(before, identity) then
        contractLog(string.format("seed change: %s/%s -> %s/%s",
            tostring(before.hash), tostring(before.slot),
            tostring(identity.hash), tostring(identity.slot)))
        -- On a server or in solo the fingerprint check above already asked the player; asking again after
        -- they answered would put the same question back up.
        local slotChanged = before.slot ~= nil and identity.slot ~= nil
            and before.slot ~= identity.slot
        if not (onServer or solo) or slotChanged then
            state.seedChangedWithUnlocks = #((_G.apInventory or {}).ships or {}) > 0
                or (_G.apCheckCount and (_G.apCheckCount().sent or 0) > 0) or false
        end

        if _G.apChecksForgetSeed then pcall(_G.apChecksForgetSeed) end
        if _G.apInventoryClear then pcall(_G.apInventoryClear) end
        if _G.apFillerForgetSeed then pcall(_G.apFillerForgetSeed) end
        if _G.apShopGiftsForgetSeed then pcall(_G.apShopGiftsForgetSeed) end
        if _G.apShopForgetSeed then pcall(_G.apShopForgetSeed) end
        if _G.apHintsForgetSeed then pcall(_G.apHintsForgetSeed) end

    end
    state.identity = {
        hash = identity.hash or (state.identity and state.identity.hash) or nil,
        slot = identity.slot or (state.identity and state.identity.slot) or nil,
    }

    local earlierRefusal = state.refusalToast
    state.refusal = nil
    state.refusalToast = nil
    state.unknownItems = 0
    state.unknownKinds = {}

    if _G.apLangResolve then
        apLangResolve(slotData.language)
    end

    local contract = slotData.contract
    if type(contract) ~= "number" then
        return refuse(apT("contract.reason.nonumber"))
    end
    state.contract = contract
    if contract > AP_CONTRACT_MAX then
        return refuse(apT("contract.reason.toonew",
            { seed = contract, mod = AP_CONTRACT_MAX }))
    end
    if contract < AP_CONTRACT_MIN then
        return refuse(apT("contract.reason.tooold",
            { seed = contract, mod = AP_CONTRACT_MIN }))
    end

    for _, field in ipairs({ "kinds", "kinds_required", "items", "loc", "caps", "goal", "shop",
                             "links", "options" }) do
        local value = slotData[field]
        if value ~= nil and type(value) ~= "table" then
            return refuse(apT("contract.reason.malformed", { field = field }))
        end
    end

    local required = missingKinds(slotData.kinds_required)
    if #required > 0 then
        return refuse(apT("contract.reason.kinds", { list = table.concat(required, ", ") }))
    end
    local optional = missingKinds(slotData.kinds)
    if #optional > 0 then
        contractLog("WARNING: kind(s) not implemented, their items will have no effect: "
            .. table.concat(optional, ", "))
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("contract.partial", { list = table.concat(optional, ", ") }))
        end
    end

    state.goal = slotData.goal
    state.startShip = slotData.start_ship
    state.multiverse = slotData.multiverse == true
    if _G.apApplyEventBeacons then apApplyEventBeacons(slotData.event_beacons) end
    if _G.apCrewNamesConfigure then apCrewNamesConfigure(slotData.crew_names, slotData.players) end
    state.layouts = nil
    state.layoutList = nil
    if type(slotData.layouts) == "table" then
        state.layouts = {}
        state.layoutList = slotData.layouts
        for _, blueprint in ipairs(slotData.layouts) do
            state.layouts[blueprint] = true
        end
    end
    state.seedName = slotData.seed_name
    state.options = slotData.options or {}
    if _G.apApplySectorEvent then apApplySectorEvent() end
    state.logic = type(slotData.logic) == "table" and slotData.logic or nil
    state.kestrelLocked = slotData.kestrel_locked == true
    state.receivedByIndex = {}

    state.itemDescriptors = slotData.items or {}
    state.capTotals = slotData.caps or {}
    state.systemCapsActive = slotData.system_caps ~= false
    state.blueprintsActive = slotData.system_blueprints ~= false
    state.locNames = slotData.loc or {}
    state.locKeys = {}
    for key, name in pairs(state.locNames) do
        state.locKeys[name] = key
    end


    local failed = {}
    local function configure(name, fn, arg)
        local ok, err = pcall(fn, arg)
        if not ok then
            failed[#failed + 1] = name
            contractLog("CONFIGURATION FAILED (" .. name .. "): " .. tostring(err))
        end
        return ok
    end

    if slotData.shop and _G.apShopConfigure then
        configure("shop", _G.apShopConfigure, slotData.shop)
        if type(slotData.shop.slots) == "number" then
            _G.apShopSlotCount = math.floor(slotData.shop.slots)
        end
    end
    -- Solo has no one to share with, and a link the seed does not mention must not stay on from the last seed.
    local links = solo and {} or (slotData.links or {})
    local off = { enabled = false }
    if _G.apDeathLinkConfigure then
        local death = { cloned = false }
        for key, value in pairs(links.death or off) do
            death[key] = value
        end
        configure("DeathLink", _G.apDeathLinkConfigure, death)
    end
    if _G.apEnergyLinkConfigure then
        configure("EnergyLink", _G.apEnergyLinkConfigure, links.energy or off)
    end
    _G.apTrapLink = _G.apTrapLink or {}
    _G.apTrapLink.enabled = links.trap ~= nil and links.trap.enabled == true

    local descriptorCount = 0
    for _ in pairs(state.itemDescriptors) do
        descriptorCount = descriptorCount + 1
    end

    state.connected = true
    contractLog(string.format("seed accepted: contract %d, %d item descriptor(s)",
        contract, descriptorCount))
    if earlierRefusal ~= nil and _G.apNotifyWithdraw then
        _G.apNotifyWithdraw(earlierRefusal)
    end
    state.refusal = nil
    if not solo and _G.apSoloLeave then
        _G.apSoloLeave()
    end

    if #failed > 0 then
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("contract.partial", { list = table.concat(failed, ", ") }))
        end
    end
    warnVersion(slotData.world_version)
    return true
end

-- Its Archipelago class, for the journal's colours. A seed made before 0.5 does not say: guessed from the kind.
local GUESSED_CLASS = { trap = "t", filler = "f", ship = "p", cap = "p", archive = "p" }
local function itemClass(descriptor)
    if descriptor.c == "p" or descriptor.c == "u" or descriptor.c == "t" or descriptor.c == "f" then
        return descriptor.c
    end
    return GUESSED_CLASS[descriptor.k] or "u"
end

local function announceLostItem(itemName, key)
    if _G.apNotifyStatus then
        _G.apNotifyStatus(apT(key or "item.unknown", { name = tostring(itemName) }))
    end
end

-- The "in logic" marker (seeds from 0.6 on): a light copy of the logic, what each layout needs and how many
-- system blueprints each check needs, against the items received so far. Since 0.6.1 a system level's ways also
-- list its Progressive items, one name per copy (older seeds mark every level once the system can be had).
-- Power needs are left out.
local function receivedCounts()
    local counts = {}
    for _, name in pairs(state.receivedByIndex or {}) do
        counts[name] = (counts[name] or 0) + 1
    end
    -- Progressive Unlocks the System: a Progressive item held counts as its blueprint, once.
    local credited = {}
    for source, blueprint in pairs(((state.logic or {}).unlocks) or {}) do
        if (counts[source] or 0) > 0 and not credited[blueprint] then
            credited[blueprint] = true
            counts[blueprint] = (counts[blueprint] or 0) + 1
        end
    end
    return counts
end

local function hasAll(counts, names)
    local wanted = {}
    for _, name in ipairs(names or {}) do
        wanted[name] = (wanted[name] or 0) + 1
    end
    for name, count in pairs(wanted) do
        if (counts[name] or 0) < count then
            return false
        end
    end
    return true
end

function apInLogic(checkKey)
    local logic = state.logic
    if logic == nil or logic.checks == nil then
        return nil
    end
    local entry = logic.checks[checkKey]
    if entry == nil then
        return nil
    end
    local counts = receivedCounts()
    local have = 0
    for _, name in ipairs(logic.blueprint_items or {}) do
        have = have + (counts[name] or 0)
    end
    if have < (entry.bp or 0) then
        return false
    end
    -- With shop_per_ship, a deep shop slot is only sold aboard its owner: only the owner's passes open it.
    -- Seeds made before this fix list every layout, so the owner is worked out here.
    local owner, perClass
    local slot = tonumber(tostring(checkKey):match("^shop:(%d+)$"))
    local config = _G.apShopConfig or {}
    if slot ~= nil and (entry.pass or 0) > 0 and config.owners ~= nil then
        owner = config.owners[math.floor((slot - 1) / (config.sectors or 1)) % #config.owners + 1]
        perClass = config.per == "per_class"
    end
    -- One layout of the seed, received, past the sectors this check asks, with the systems it needs.
    for _, way in ipairs(entry.ways or {}) do
        local passName = (logic.passes or {})[way.l]
        local needs = (logic.layouts or {})[way.l]
        local aboard = owner == nil or way.l == owner or (perClass and way.l:gsub("_[23]$", "") == owner)
        local passed = (entry.pass or 0) == 0
        if not passed and type(passName) == "table" then
            -- sector_passes_in_keys: the key, as many copies as the one carrying that pass.
            local wanted = (passName.n or {})[entry.pass]
            passed = wanted ~= nil and (counts[passName.k] or 0) >= wanted
        elseif not passed then
            passed = passName ~= nil and (counts[passName] or 0) >= entry.pass
        end
        if needs ~= nil and aboard and hasAll(counts, needs) and hasAll(counts, way.i) and passed then
            return true
        end
    end
    return false
end

function apNoteReceived(itemName, index)
    if index ~= nil and index >= 0 and state.receivedByIndex ~= nil then
        state.receivedByIndex[index] = tostring(itemName)
    end
end

function apReceiveItem(itemName, sender, isReplay, index)
    apNoteReceived(itemName, index)
    -- A refused seed still sends its items; they come again once it is accepted.
    if state.refusal ~= nil then
        contractLog("item ignored, the seed is refused: " .. tostring(itemName))
        return false
    end
    local descriptor = state.itemDescriptors[itemName]
    if descriptor == nil then
        state.unknownItems = state.unknownItems + 1
        contractLog("item received without descriptor: " .. tostring(itemName))
        -- The seed lists every item it holds: one it does not name was given from outside it (!getitem).
        announceLostItem(itemName, "item.not_in_seed")
        return false
    end

    local kind = descriptor.k
    if not (_G.apSupportedKinds or {})[kind] then
        state.unknownKinds[kind] = (state.unknownKinds[kind] or 0) + 1
        contractLog("kind not implemented: " .. tostring(kind) .. " (item " .. tostring(itemName) .. ")")
        announceLostItem(itemName)
        return false
    end

    if _G.apQueueItem == nil then
        contractLog("delivery queue unavailable, item ignored: " .. tostring(itemName))
        return false
    end

    if not isReplay and _G.apRecordReceived then
        apRecordReceived(itemName, sender, index, itemClass(descriptor))
    end

    -- A bundle is several shop items at once; it counts as received once its last one is through.
    if kind == "bundle" then
        local blueprints = descriptor.bps or {}
        local names = descriptor.names or {}
        for position, blueprint in ipairs(blueprints) do
            apQueueItem({
                kind = "shop",
                bp = blueprint,
                display = names[position] or blueprint,
                sender = sender,
                isReplay = isReplay == true,
                index = position == #blueprints and index or nil,
            })
        end
        return #blueprints > 0
    end

    return apQueueItem({
        -- A layout that needs no key is received like any ship: apShipReceived knows the seed is independent.
        -- A progressive ship key is a ship too: "bps" says which layout each copy gives.
        kind = (kind == "layout" or kind == "progressive_ship") and "ship" or kind,
        bp = descriptor.bp,
        bps = kind == "progressive_ship" and descriptor.bps or nil,
        sys = descriptor.sys,
        ship = descriptor.ship,
        res = descriptor.res,
        eff = descriptor.eff,
        race = descriptor.race,
        skill = descriptor.skill,
        tiers = descriptor.tiers,
        hat = descriptor.hat,
        n = descriptor.n or 1,
        ub = descriptor.ub == true or nil,
        display = itemName,
        sender = sender,
        isReplay = isReplay == true,
        index = index,
    })
end

local function copy(value)
    if type(value) ~= "table" then
        return value
    end
    local result = {}
    for key, inner in pairs(value) do
        result[key] = copy(inner)
    end
    return result
end

local SEED_GLOBALS = { "apInventory", "apDeathLink", "apEnergyLink", "apTrapLink" }

function apRunIsolated(fn)
    local before = {}
    for _, name in ipairs(SEED_GLOBALS) do
        before[name] = copy(_G[name])
    end
    local ok, err = pcall(fn)
    for _, name in ipairs(SEED_GLOBALS) do
        local current = _G[name]
        if type(current) == "table" and type(before[name]) == "table" then
            for key in pairs(current) do
                current[key] = nil
            end
            for key, value in pairs(before[name]) do
                current[key] = copy(value)
            end
        else
            _G[name] = copy(before[name])
        end
    end
    apContractResetForTesting()
    return ok, err
end

function apSeedFingerprint(identity)
    local hash = tostring((identity or state.identity or {}).hash or "")
    local fingerprint = 0
    for index = 1, #hash do
        fingerprint = (fingerprint * 31 + hash:byte(index)) % 2147483647
    end
    return fingerprint
end

function apSeedIsMultiverse()
    return state.multiverse == true
end

function apGoal()
    return state.goal
end

function apSeedOption(name)
    return (state.options or {})[name]
end

-- The seed's ships, one entry per class in the seed's order. Without a list, the base game's ships.
function apSeedShips()
    if state.layoutList == nil then
        return (_G.apGameData or {}).ships or {}
    end
    local ships, seen = {}, {}
    for _, blueprint in ipairs(state.layoutList) do
        local class = tostring(blueprint):gsub("_[23]$", "")
        if not seen[class] then
            seen[class] = true
            ships[#ships + 1] = { name = class, layouts = 3 }
        end
    end
    return ships
end

-- Older seeds do not list their layouts: all of them are in.
function apLayoutInSeed(blueprint)
    return state.layouts == nil or state.layouts[blueprint] == true
end

function apSeedKestrelLocked()
    return state.kestrelLocked == true
end

function apSeedStartShip()
    return state.startShip
end

-- With layout_unlocks: items the seed has a Type B or C among its items; with vanilla it has none, and
-- FTL unlocks them itself. Read from the items so older seeds, which do not send that option, work too.
-- With independent, those items come as "layout": a Type B or C then needs no key.
local layoutItemsFor, layoutItems, layoutsIndependent = nil, false, false

local function readLayoutItems()
    local descriptors = state.itemDescriptors or {}
    if layoutItemsFor == descriptors then
        return
    end
    layoutItemsFor, layoutItems, layoutsIndependent = descriptors, false, false
    for _, descriptor in pairs(descriptors) do
        if type(descriptor) == "table" and descriptor.k == "progressive_ship" then
            layoutItems = true
        elseif type(descriptor) == "table" and type(descriptor.bp) == "string" and descriptor.bp:match("_[23]$") then
            if descriptor.k == "layout" then
                layoutItems, layoutsIndependent = true, true
            elseif descriptor.k == "ship" then
                layoutItems = true
            end
        end
    end
end

function apSeedHasLayoutItems()
    readLayoutItems()
    return layoutItems
end

function apSeedLayoutsIndependent()
    readLayoutItems()
    return layoutsIndependent
end

function apSeedChangeLeftovers()
    return state.seedChangedWithUnlocks == true
end

function apSeedChangeAcknowledged()
    state.seedChangedWithUnlocks = false
end

function apSeedChangeReason()
    return state.seedChangeReason or "seedchange"
end

function apSeedChangeFingerprint()
    return state.refusedFingerprint
end

function apSeedChangeSlot()
    return state.refusedSlot
end

function apOwnSlotName()
    return (state.identity or {}).slot
end

function apSlotNumber(slot)
    local number = 0
    slot = tostring(slot)
    for index = 1, #slot do
        number = (number * 31 + slot:byte(index)) % 2147483647
    end
    return number
end

-- Two slots of one seed share its fingerprint, not their progress: what is kept per seed is kept per slot too.
function apSlotSuffix()
    local slot = apOwnSlotName()
    if slot == nil or slot == "" then
        return ""
    end
    return "_" .. tostring(apSlotNumber(slot))
end

function apSeedLoaded()
    return state.connected == true
end

function apSeedSummary()
    if not state.connected then
        return nil
    end
    return {
        ship = state.startShip,
        name = state.seedName,
        goal = state.goal,
        options = state.options or {},
        links = {
            death = _G.apDeathLink and _G.apDeathLink.offered or false,
            energy = _G.apEnergyLink and _G.apEnergyLink.enabled or false,
            trap = _G.apTrapLink and _G.apTrapLink.enabled or false,
        },
    }
end

function apLocationNameFor(checkKey)
    return (state.locNames or {})[checkKey]
end

-- Every achievement the seed has a check for.
function apSeedAchievements()
    local found = {}
    for key in pairs(state.locNames or {}) do
        local achievement = tostring(key):match("^ach:(.+)$")
        if achievement then
            found[#found + 1] = achievement
        end
    end
    table.sort(found)
    return found
end

function apSystemCapsActive()
    return state.systemCapsActive ~= false
end

function apSystemBlueprintsActive()
    return state.blueprintsActive ~= false
end

function apSystemCapTotal(system)
    return (state.capTotals or {})[system]
end

function apSeedKnowsLocations()
    return next(state.locNames or {}) ~= nil
end

function apCheckKeyFor(locationName)
    return (state.locKeys or {})[locationName] or locationName
end

function apContractResetForTesting()
    state.connected = false
    state.contract = nil
    state.refusal = nil
    state.unknownItems = 0
    state.unknownKinds = {}
    state.itemDescriptors = {}
    state.capTotals = {}
    state.locNames = {}
    state.locKeys = {}
    state.goal = nil
    state.layouts = nil
    state.layoutList = nil
    state.startShip = nil
    state.seedName = nil
    state.options = {}
    state.logic = nil
    state.kestrelLocked = false
    state.receivedByIndex = {}
    state.identity = nil
    state.lastIdentity = nil
    state.systemCapsActive = true
    state.blueprintsActive = true
end

function apContractUnload()
    if _G.apApplyEventBeacons then apApplyEventBeacons("marked") end
    local identity = state.identity or state.lastIdentity
    apContractResetForTesting()
    state.lastIdentity = identity
    contractLog("seed unloaded")
end

function apContractStatus()
    if state.refusal then
        contractLog("seed REFUSED: " .. state.refusal)
        return
    end
    if not state.connected then
        contractLog("no seed applied (offline)")
        return
    end
    contractLog("contract " .. tostring(state.contract) .. ", seed accepted")
    if state.unknownItems > 0 then
        contractLog("  " .. state.unknownItems .. " item(s) received without descriptor")
    end
    for kind, count in pairs(state.unknownKinds) do
        contractLog("  kind not implemented \"" .. kind .. "\": " .. count .. " item(s) with no effect")
    end
end

script.on_internal_event(Defines.InternalEvents.MAIN_MENU, function()
    if state.unknownItems > 0 or next(state.unknownKinds) ~= nil then
        apContractStatus()
    end
end)

contractLog("contract module loaded (console: LUA apContractStatus())")
