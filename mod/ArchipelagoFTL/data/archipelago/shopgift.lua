local TAG = "[AP-gift] "

local function giftLog(message)
    log(TAG .. message)
end

local GIFT_BLUEPRINTS = {}
for numero = 1, 12 do
    GIFT_BLUEPRINTS[numero] = "AP_GIFT_" .. numero
end

local function giftSlot(gift)
    local slot = gift and tostring(gift.location or ""):match("^shop:(%d+)$")
    return slot and tonumber(slot) or nil
end

-- A package's sector and ship come from its slot number, counted the same way as in the apworld.
local function giftSector(gift)
    local sectors = (_G.apShopConfig or {}).sectors
    local slot = giftSlot(gift)
    if sectors == nil or slot == nil then
        return nil
    end
    return (slot - 1) % sectors + 1
end

local function giftOwner(gift)
    local config = _G.apShopConfig or {}
    local slot = giftSlot(gift)
    if config.owners == nil or slot == nil then
        return nil
    end
    return config.owners[math.floor((slot - 1) / (config.sectors or 1)) % #config.owners + 1]
end

local function flying()
    local ok, name = pcall(function() return Hyperspace.ships.player.myBlueprint.blueprintName end)
    if not ok or name == nil then
        return nil
    end
    name = tostring(name)
    return (_G.apShopConfig or {}).per == "per_class" and name:gsub("_[23]$", "") or name
end

local function ownerAboard(gift)
    local owner = giftOwner(gift)
    return owner == nil or owner == flying()
end

local function currentSector()
    local ok, level = pcall(function() return Hyperspace.App.world.starMap.worldLevel end)
    return ok and tonumber(level) and math.floor(level) + 1 or nil
end

local function soldHere(gift)
    local sector = giftSector(gift)
    return (sector == nil or sector == currentSector()) and ownerAboard(gift)
end

local function sectorReached(gift)
    local sector = giftSector(gift)
    return (sector == nil or sector <= (currentSector() or 1)) and ownerAboard(gift)
end

local function shipClassOf(base)
    local ok, class = pcall(function()
        local bp = Hyperspace.Global.GetInstance():GetBlueprints():GetShipBlueprint(base, -1)
        return bp ~= nil and bp.shipClass:GetText() or nil
    end)
    if ok and type(class) == "string" and class ~= "" then
        return class
    end
    return _G.apShipLabel and apShipLabel(base) or base
end

-- The ship (class or layout) and the sector a shop slot is sold on, each nil when any will do.
function apShopSlotWhere(key)
    local gift = { location = tostring(key) }
    if giftSlot(gift) == nil then
        return nil, nil
    end
    return giftOwner(gift), giftSector(gift)
end

-- Where a shop slot is sold in this seed ("Kestrel Cruiser B, sector 6"), as hints say it: nil when anywhere.
function apShopPlace(key)
    local gift = { location = tostring(key) }
    if giftSlot(gift) == nil then
        return nil
    end
    local parts = {}
    local owner = giftOwner(gift)
    if owner ~= nil then
        local label = shipClassOf((tostring(owner):gsub("_[23]$", "")))
        if (_G.apShopConfig or {}).per == "per_layout" then
            local variant = tostring(owner):match("_([23])$")
            label = label .. " " .. (variant == "2" and "B" or variant == "3" and "C" or "A")
        end
        parts[#parts + 1] = label
    end
    local sector = giftSector(gift)
    if sector ~= nil then
        parts[#parts + 1] = apT("shop.place.sector", { n = sector })
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

function apShopPages()
    local slots = tonumber(_G.apShopSlotCount) or 0
    local sectors = (_G.apShopConfig or {}).sectors
    local owners = #((_G.apShopConfig or {}).owners or {})
    if sectors ~= nil or owners > 0 then
        return math.max(1, math.min(4, math.ceil(slots / (sectors or 1) / math.max(1, owners) / 3)))
    end
    if slots > 100 then return 4 end
    if slots > 60 then return 3 end
    if slots > 30 then return 2 end
    return 1
end

local function visibleGifts()
    return 3 * apShopPages()
end

local function announceSize()
    pcall(function()
        Hyperspace.playerVariables.ap_shop_pages = apShopPages()
    end)
end

local DEAL_BLUEPRINTS = { "AP_DEAL_1", "AP_DEAL_2", "AP_DEAL_3", "AP_DEAL_4", "AP_DEAL_5", "AP_DEAL_6" }

local DEAL_REWARD = { 35, 55, 80, 60, 90, 130 }
-- Their price in the store (blueprints.xml.append), put back when a deal opens again.
local DEAL_COST = { 5, 10, 15, 5, 10, 15 }

-- shop_deal_scrap: the deals' scrap, in percent (100 by default). At 0 the deals are off: they show as closed.
local function dealPercent()
    local value = _G.apSeedOption and apSeedOption("shop_deal_scrap")
    return math.max(0, math.min(200, math.floor(tonumber(value) or 100)))
end

local function dealReward(index)
    return math.floor((DEAL_REWARD[index] or 30) * dealPercent() / 100)
end

-- The blood pacts, on the shop's second page: more scrap, and a chance in a hundred to lose a crew member for
-- good, Clone Bay or not.
local DEAL_BLOOD = { [4] = 5, [5] = 10, [6] = 20 }

local DEAL_SELF_CHANCE = 34

_G.apShopGifts = {}

local sold = {}

local function alreadyGone(key)
    if key == nil then
        return true
    end
    if sold[key] then
        return true
    end
    return _G.apCheckAlreadySent ~= nil and _G.apCheckAlreadySent(key) == true
end

local assignment = {}
-- shop_hints: the packages already hinted, whether the player is at an Archipelago beacon now, and whether the
-- shelf of that beacon was already hinted (a bought box stays empty until the next shop: its replacement waits).
local hintedGifts = {}
local atApShop = false
local shelfHinted = false

local dealsSigned = {}

local function giftDesc(name)
    local ok, blueprint = pcall(function()
        return Hyperspace.Blueprints:GetWeaponBlueprint(name)
    end)
    if ok and blueprint ~= nil and tostring(blueprint.name) == name then
        return blueprint.desc
    end
    return nil
end

local function dealDesc(name)
    local ok, blueprint = pcall(function()
        return Hyperspace.Blueprints:GetAugmentBlueprint(name)
    end)
    if ok and blueprint ~= nil and tostring(blueprint.name) == name then
        return blueprint.desc
    end
    return nil
end

local KIND_KEY = {
    progression = "shop.kind.progression",
    useful = "shop.kind.useful",
    filler = "shop.kind.filler",
    trap = "shop.kind.trap",
}

local KIND_ART = {
    progression = "ap_gift_progression",
    useful = "ap_gift_useful",
    filler = "ap_gift_filler",
    trap = "ap_gift_trap",
}

local function setGiftArt(blueprintName, kind)
    pcall(function()
        local blueprint = Hyperspace.Blueprints:GetWeaponBlueprint(blueprintName)
        if blueprint ~= nil and tostring(blueprint.name) == blueprintName then
            blueprint.weaponArt = KIND_ART[kind] or "ap_gift"
        end
    end)
end

local BASE_PRICE = { progression = 70, useful = 30, filler = 10, trap = 10 }

local function offerFor(gift)
    local offers = (_G.apShopConfig or {}).offers
    local offer = type(offers) == "table" and gift ~= nil and gift.location ~= nil
        and offers[gift.location] or nil
    return type(offer) == "table" and offer or {}
end

local function giftPrice(gift)
    if gift == nil then
        return 0
    end
    local fixed = tonumber(gift.cost) or tonumber(offerFor(gift).price)
    if fixed ~= nil then
        return math.max(1, math.floor(fixed))
    end
    return BASE_PRICE[gift.kind] or BASE_PRICE.useful
end


local EMPTY_TEXTS = {
    noseed = { "shop.slot.noseed.title", "shop.slot.noseed.short", "shop.slot.noseed.body" },
    waiting = { "shop.slot.waiting.title", "shop.slot.waiting.short", "shop.slot.waiting.body" },
    sector = { "shop.slot.sector.title", "shop.slot.sector.short", "shop.slot.sector.body" },
    ship = { "shop.slot.ship.title", "shop.slot.ship.short", "shop.slot.ship.body" },
    later = { "shop.slot.later.title", "shop.slot.later.short", "shop.slot.later.body" },
    empty = { "shop.slot.empty.title", "shop.slot.empty.short", "shop.slot.empty.body" },
}

-- Why a shop slot is empty, from what the player can act on: wait, go to a sector, fly another ship, or nothing.
local function emptyReason()
    local gifts = _G.apShopGifts or {}
    local linked = _G.apContractState ~= nil and _G.apContractState.connected == true
    if #gifts == 0 and not linked then
        return "noseed", {}
    end
    if _G.apShopWaiting and apShopWaiting() then
        return "waiting", {}
    end
    local here = currentSector() or 1
    local nextSector, otherShips, earlier = nil, {}, false
    for _, gift in ipairs(gifts) do
        if not alreadyGone(gift.location or gift.item) then
            local sector = giftSector(gift)
            if not ownerAboard(gift) then
                local owner = giftOwner(gift)
                if owner and not otherShips[owner] then
                    otherShips[owner] = true
                    otherShips[#otherShips + 1] = owner
                end
            elseif sector ~= nil and sector > here then
                nextSector = math.min(nextSector or sector, sector)
            elseif sector ~= nil and sector < here then
                earlier = true
            end
        end
    end
    if nextSector then
        return "sector", { n = nextSector }
    end
    if #otherShips > 0 then
        local names = {}
        for index = 1, math.min(2, #otherShips) do
            names[#names + 1] = shipClassOf(tostring(otherShips[index]):gsub("_[23]$", ""))
        end
        return "ship", { ship = table.concat(names, ", ") }
    end
    if earlier then
        return "later", {}
    end
    return "empty", {}
end

function apShopEmptyReason()
    return emptyReason()
end

local function writeGift(blueprintName, gift)
    local desc = giftDesc(blueprintName)
    if desc == nil then
        giftLog("gift blueprint missing: " .. tostring(blueprintName)
            .. " (is blueprints.xml.append not loaded?)")
        return false
    end

    if gift == nil then
        setGiftArt(blueprintName, nil)
        local reason, params = emptyReason()
        local keys = EMPTY_TEXTS[reason]
        desc.title.data = apT(keys[1], params)
        desc.shortTitle.data = apT(keys[2], params)
        desc.description.data = apT(keys[3], params)
        desc.title.isLiteral = true
        desc.shortTitle.isLiteral = true
        desc.description.isLiteral = true
        desc.tooltip.data = desc.description.data
        desc.tooltip.isLiteral = true
        desc.cost = 0
        return true
    end

    setGiftArt(blueprintName, gift.kind)

    local who = tostring(gift.slot or "?")
    local me = _G.apOwnSlotName and _G.apOwnSlotName() or nil
    local forMe = gift.mine == true or (me ~= nil and who == tostring(me))

    desc.title.data = forMe and apT("shop.slot.title.self")
        or apT("shop.slot.title", { slot = who })
    desc.title.isLiteral = true

    if forMe then
        desc.shortTitle.data = apT("shop.slot.self.short")
    else
        desc.shortTitle.data = _G.apTruncate and _G.apTruncate(who, 12) or who
    end
    desc.shortTitle.isLiteral = true

    local details = { tostring(gift.item or apT("shop.slot.unknown_item")) }
    if gift.game ~= nil and tostring(gift.game) ~= "" then
        details[#details + 1] = tostring(gift.game)
    end
    local sphere = tonumber(gift.sphere) or tonumber(offerFor(gift).sphere)
    if sphere ~= nil then
        details[#details + 1] = apT("shop.slot.sphere", { n = math.floor(sphere) })
    end
    if gift.kind ~= nil then
        details[#details + 1] = KIND_KEY[gift.kind] and apT(KIND_KEY[gift.kind])
            or tostring(gift.kind)
    end
    local text = details[1] .. "\n" .. table.concat(details, ", ", 2)

    desc.description.data = text
    desc.description.isLiteral = true
    desc.tooltip.data = text
    desc.tooltip.isLiteral = true

    desc.cost = giftPrice(gift)
    return true
end

-- FTL saves the store's boxes with the run, not what this module put in them: each box's shop slot is saved in a
-- run variable too, so a Continue finds the package left on the shelf in its own box, not in the one already sold.
local function savedSlot(rank)
    local ok, value = pcall(function() return Hyperspace.playerVariables["ap_gift_box_" .. rank] end)
    value = ok and math.floor(tonumber(value) or 0) or 0
    return value > 0 and value or nil
end

-- A saved slot whose package isn't in the list yet (Continue offline, or before the server's scout) is kept as it is.
local function saveSlots(unknown)
    for rank, blueprintName in ipairs(GIFT_BLUEPRINTS) do
        local slot = giftSlot(assignment[blueprintName]) or unknown[rank] or 0
        pcall(function() Hyperspace.playerVariables["ap_gift_box_" .. rank] = slot end)
    end
end

local function giftAtSlot(slot)
    for _, gift in ipairs(_G.apShopGifts or {}) do
        if giftSlot(gift) == slot then
            return gift
        end
    end
    return nil
end

function apApplyShopGifts()
    local applied = 0
    local function giftKey(gift)
        return gift and (gift.location or gift.item) or nil
    end

    local placed = {}
    local restored = {}
    local unknown = {}
    for rank, blueprintName in ipairs(GIFT_BLUEPRINTS) do
        local slot = savedSlot(rank)
        if slot ~= nil then
            restored[blueprintName] = true
            local gift = giftAtSlot(slot)
            if gift == nil then
                unknown[rank] = slot
            end
            local key = giftKey(gift)
            if gift ~= nil and not placed[key] and not alreadyGone(key) and soldHere(gift) then
                assignment[blueprintName] = gift
                placed[key] = true
            else
                assignment[blueprintName] = nil
            end
        end
    end
    for _, blueprintName in ipairs(GIFT_BLUEPRINTS) do
        if not restored[blueprintName] then
            local current = assignment[blueprintName]
            local key = giftKey(current)
            if not placed[key] and not alreadyGone(key) and soldHere(current) then
                placed[key] = true
            else
                assignment[blueprintName] = nil
            end
        end
    end

    announceSize()
    local nextGift = 1
    for rank, blueprintName in ipairs(GIFT_BLUEPRINTS) do
        if rank > visibleGifts() then
            assignment[blueprintName] = nil
        elseif assignment[blueprintName] == nil then
            while nextGift <= #_G.apShopGifts do
                local candidate = _G.apShopGifts[nextGift]
                local key = giftKey(candidate)
                if alreadyGone(key) or placed[key] or not soldHere(candidate) then
                    nextGift = nextGift + 1
                else
                    break
                end
            end
            local gift = _G.apShopGifts[nextGift]
            if gift ~= nil then
                assignment[blueprintName] = gift
                placed[giftKey(gift)] = true
                nextGift = nextGift + 1
            end
        end

        local gift = assignment[blueprintName]
        if writeGift(blueprintName, gift) and gift ~= nil then
            applied = applied + 1
        end
    end
    saveSlots(unknown)

    for index, blueprintName in ipairs(DEAL_BLUEPRINTS) do
        local desc = dealDesc(blueprintName)
        if dealPercent() == 0 then
            dealsSigned[blueprintName] = true
        end
        if desc ~= nil and dealsSigned[blueprintName] and dealPercent() == 0 then
            desc.title.data = apT("deal.closed.title")
            desc.title.isLiteral = true
            desc.shortTitle.data = apT("deal.closed.short")
            desc.shortTitle.isLiteral = true
            desc.description.data = apT("deal.closed.body")
            desc.description.isLiteral = true
            -- A closed deal costs nothing: a click must not take scrap for nothing.
            desc.cost = 0
        elseif desc ~= nil and not dealsSigned[blueprintName] then
            desc.cost = DEAL_COST[index] or 5
            local reward = tostring(dealReward(index))
            local blood = DEAL_BLOOD[index]
            desc.title.data = apT(blood and "deal.blood.title" or "deal.title", { scrap = reward })
            desc.title.isLiteral = true
            desc.shortTitle.data = apT("deal.short", { scrap = reward })
            desc.shortTitle.isLiteral = true
            desc.description.data = apT("deal.body", { scrap = reward })
                .. (blood and ("\n\n" .. apT("deal.blood.risk", { chance = blood })) or "")
            desc.description.isLiteral = true
            desc.tooltip.data = desc.description.data
            desc.tooltip.isLiteral = true
        end
    end
    if applied > 0 then
        giftLog(applied .. " gift(s) displayed in the Archipelago shop")
    end
    -- Only the shelf found on arrival is hinted. When the scout came in after the arrival, this is that shelf.
    if atApShop and not shelfHinted then
        apShopGiftsHintSeen()
    end
    return applied
end

-- shop_hints "seen": the packages on display at an Archipelago beacon become hints, once each, so their owners
-- know where their item waits. A seed from before the option hints nothing.

local function shopHintsOn()
    local value = _G.apSeedOption and apSeedOption("shop_hints")
    return value == 1 or value == "seen"
end

function apShopGiftsHintSeen()
    if not shopHintsOn() or _G.apSoloEnabled or _G.apNetHintLocation == nil then
        return 0
    end
    local hinted = 0
    for rank, blueprintName in ipairs(GIFT_BLUEPRINTS) do
        local gift = assignment[blueprintName]
        local key = gift and gift.location
        if rank <= visibleGifts() and key ~= nil then
            shelfHinted = true
        end
        if rank <= visibleGifts() and key ~= nil and not hintedGifts[key] and not alreadyGone(key) then
            local name = _G.apLocationNameFor and apLocationNameFor(key)
            if name ~= nil and apNetHintLocation(name) then
                hintedGifts[key] = true
                hinted = hinted + 1
            end
        end
    end
    if hinted > 0 then
        giftLog(hinted .. " package(s) seen in the Archipelago shop, hinted on the server")
    end
    return hinted
end

function apShopGiftsAtApShop(here)
    atApShop = here == true
    shelfHinted = false
    if atApShop then
        apShopGiftsHintSeen()
    end
end

_G.apShopSlotCount = 0

function apShopSlotKeys()
    local keys = {}
    for slot = 1, (_G.apShopSlotCount or 0) do
        keys[#keys + 1] = "shop:" .. slot
    end
    return keys
end

-- What a shop slot held, bought or not: { item, slot, kind }, or nil before the scout.
function apShopSlotContent(key)
    key = tostring(key)
    for _, gift in ipairs(_G.apShopGifts or {}) do
        if tostring(gift.location or "") == key then
            return gift
        end
    end
    return nil
end

function apShopGiftsScouted(scouted)
    if type(scouted) ~= "table" then
        return false
    end
    giftLog(#scouted .. " location(s) scouted from the server")
    return apShopGiftsConfigure(scouted)
end

function apShopGiftsForgetSeed()
    sold = {}
    dealsSigned = {}
    giftLog("new seed: gifts and deals become available again")
end

function apShopGiftsConfigure(gifts, source)
    hintedGifts = {}
    if type(gifts) ~= "table" then
        return false
    end
    if source == "demo" and ((_G.apNetConnected and _G.apNetConnected()) or _G.apSoloEnabled) then
        giftLog("a seed is loaded: the shop keeps its items, not the demo")
        return false
    end
    _G.apShopGifts = gifts
    assignment = {}
    apApplyShopGifts()
    return true
end

-- Packages bought while the ship had no room: the module never put them aboard.
local boughtWithoutRoom = {}

function apShopPackageBought(blueprintName)
    boughtWithoutRoom[blueprintName] = true
end

local function playerHas(blueprintName)
    if boughtWithoutRoom[blueprintName] then
        boughtWithoutRoom[blueprintName] = nil
        return true
    end
    local found = false
    pcall(function()
        local equipment = Hyperspace.App.gui.equipScreen
        if equipment ~= nil then
            local cargo = equipment:GetCargoHold()
            for i = 0, cargo:size() - 1 do
                if tostring(cargo[i]) == blueprintName then
                    found = true
                    return
                end
            end
        end
        local weapons = Hyperspace.ships.player:GetWeaponList()
        for i = 0, weapons:size() - 1 do
            local weapon = weapons[i]
            if weapon ~= nil and tostring(weapon.blueprint.name) == blueprintName then
                found = true
                return
            end
        end
    end)
    return found
end

local function playerHasAugment(name)
    local ok, found = pcall(function()
        local list = Hyperspace.ships.player:GetAugmentationList()
        for i = 0, list:size() - 1 do
            if tostring(list[i]) == name then
                return true
            end
        end
        return false
    end)
    if ok then
        return found
    end

    local okHas, has = pcall(function()
        return Hyperspace.ships.player:HasAugmentation(name)
    end)
    return okHas and has == true
end

local function displayedPrice(blueprintName, gift)
    if gift ~= nil then
        return giftPrice(gift)
    end
    local desc = giftDesc(blueprintName)
    return desc ~= nil and math.floor(tonumber(desc.cost) or 0) or 0
end

local function collect(index, blueprintName)
    local gift = assignment[blueprintName]
    local paid = displayedPrice(blueprintName, gift)
    if gift == nil then
        giftLog("empty slot bought (" .. blueprintName .. "): nothing to send, item removed")
        pcall(function()
            Hyperspace.ships.player:RemoveItem(blueprintName, true)
        end)
        return
    end
    sold[gift.location or gift.item or blueprintName] = true

    pcall(function()
        Hyperspace.ships.player:RemoveItem(blueprintName, true)
    end)

    local who = gift and gift.slot or apT("gift.someone")
    local what = gift and gift.item or apT("gift.something")

    local reallySent = true
    if gift and gift.location and _G.apSendCheck then
        reallySent = _G.apSendCheck(gift.location, gift.item) ~= false
    end

    if not reallySent then
        local price = paid
        if price > 0 then
            pcall(function()
                Hyperspace.ships.player:ModifyScrapCount(math.floor(price), false)
            end)
        end
        -- Refused because this run does not count, not because it went out before: the package stays for later.
        local seedLoaded = _G.apContractState ~= nil and _G.apContractState.connected == true
        local notCounted = seedLoaded and ((_G.apRunRefusal ~= nil and apRunRefusal() ~= nil)
            or (_G.apTutorialRunning ~= nil and apTutorialRunning()))
        if not notCounted or gift == nil or gift.location == nil then
            giftLog("gift already sent before (" .. blueprintName .. "): refunded")
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("shop.gift.already_sent", { price = tostring(price) }))
            end
            writeGift(blueprintName, nil)
        else
            sold[gift.location] = nil
            giftLog("gift not sent, this run does not count (" .. blueprintName .. "): refunded, kept on sale")
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("shop.gift.not_counted", { price = tostring(price) }))
            end
            apApplyShopGifts()
        end
        return
    end

    giftLog(string.format("gift bought: %s for %s (%s)", what, who, blueprintName))
    local me = _G.apOwnSlotName and _G.apOwnSlotName() or nil
    local forMe = gift.mine == true or (me ~= nil and tostring(gift.slot) == tostring(me))
    if _G.apNotifyStatus then
        _G.apNotifyStatus(forMe and apT("shop.gift.sent.self", { item = what })
            or apT("shop.gift.sent", { item = what, slot = who }))
    end

    apApplyShopGifts()
end

-- Never the last one: the pact costs a crew member, not the run.
local function bloodPrice(index)
    local chance = DEAL_BLOOD[index]
    if chance == nil or math.random(1, 100) > chance then
        return
    end
    local player = Hyperspace.ships.player
    local alive = {}
    local crew = player.vCrewList
    for i = 0, crew:size() - 1 do
        local member = crew[i]
        local okDrone, drone = pcall(function() return member:IsDrone() end)
        if member ~= nil and member.iShipId == 0 and not member.bDead and not (okDrone and drone) then
            alive[#alive + 1] = member
        end
    end
    if #alive < 2 then
        giftLog(string.format("deal %d: the blood price falls, but only one crew member is left: spared", index))
        return
    end
    local victim = alive[math.random(1, #alive)]
    local name = tostring(victim:GetName())
    victim:Kill(true)
    giftLog(string.format("deal %d: the blood price is paid by %s", index, name))
    if _G.apNotifyWarning then
        _G.apNotifyWarning(apT("deal.blood.taken", { name = name }))
    end
end

local function signDeal(index, blueprintName)
    dealsSigned[blueprintName] = true

    pcall(function()
        Hyperspace.ships.player:RemoveItem(blueprintName, true)
    end)

    local reward = dealReward(index)
    pcall(function()
        Hyperspace.ships.player:ModifyScrapCount(reward, false)
    end)

    local againstSelf = math.random(1, 100) <= DEAL_SELF_CHANCE

    if againstSelf then
        giftLog(string.format("deal %d: +%d scrap, and the trap is ON US, in the next fight", index, reward))
        if _G.apArmDealBacklash then
            _G.apArmDealBacklash()
        end
        if _G.apNotifyStatus then
            _G.apNotifyStatus(apT("deal.self", { scrap = reward }))
        end
    else
        local sent = _G.apTrapLinkSendToOne ~= nil and apTrapLinkSendToOne("Archipelago Deal")

        if sent then
            giftLog(string.format("deal %d: +%d scrap, the trap goes to someone else", index, reward))
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("deal.other", { scrap = reward }))
            end
        else
            giftLog(string.format(
                "deal %d: +%d scrap, no one out there to take it, the trap comes back in the next fight", index, reward))
            if _G.apArmDealBacklash then
                _G.apArmDealBacklash()
            end
            if _G.apNotifyStatus then
                _G.apNotifyStatus(apT("deal.backfired", { scrap = reward }))
            end
        end
    end

    pcall(bloodPrice, index)

    local desc = dealDesc(blueprintName)
    if desc ~= nil then
        desc.title.data = apT("deal.closed.title")
        desc.title.isLiteral = true
        desc.shortTitle.data = apT("deal.closed.short")
        desc.shortTitle.isLiteral = true
        desc.description.data = apT("deal.closed.body")
        desc.description.isLiteral = true
        desc.cost = 0
    end
end

local pollDivider = 0
local refreshOnFirstTick = false

script.on_internal_event(Defines.InternalEvents.ON_TICK, function()
    -- A continued run can call on_init before its ship exists: the shop is sorted again once it does.
    if refreshOnFirstTick and Hyperspace.ships.player ~= nil then
        refreshOnFirstTick = false
        apApplyShopGifts()
    end
    pollDivider = (pollDivider + 1) % 6
    if pollDivider ~= 0 then
        return
    end
    for index, blueprintName in ipairs(GIFT_BLUEPRINTS) do
        if playerHas(blueprintName) then
            collect(index, blueprintName)
        end
    end

    for index, blueprintName in ipairs(DEAL_BLUEPRINTS) do
        if playerHasAugment(blueprintName) then
            if dealsSigned[blueprintName] then
                pcall(function()
                    Hyperspace.ships.player:RemoveItem(blueprintName, true)
                end)
                if _G.apNotifyStatus then
                    _G.apNotifyStatus(apT(dealPercent() == 0 and "deal.off" or "deal.closed"))
                end
            else
                signDeal(index, blueprintName)
            end
        end
    end
end)

script.on_init(function()
    sold = {}
    dealsSigned = {}
    apApplyShopGifts()
    refreshOnFirstTick = true
end)

script.on_internal_event(Defines.InternalEvents.JUMP_ARRIVE, function(shipManager)
    if shipManager.iShipId ~= 0 then
        return
    end
    dealsSigned = {}
    atApShop = false
    shelfHinted = false
    apApplyShopGifts()
end)

function apShopGiftsResetForTesting()
    sold = {}
    dealsSigned = {}
    assignment = {}
    if _G.apForgetChecksForTesting then
        _G.apForgetChecksForTesting()
    end
    apApplyShopGifts()
    giftLog("shop reset to fresh (tests)")
end

local function offerCopy(gift)
    local me = _G.apOwnSlotName and _G.apOwnSlotName() or nil
    return { item = gift.item, slot = gift.slot, sphere = gift.sphere, kind = gift.kind,
             cost = gift.cost, location = gift.location, game = gift.game,
             mine = gift.mine == true or (me ~= nil and tostring(gift.slot) == tostring(me)) }
end

function apShopGiftPeekNext()
    for _, gift in ipairs(_G.apShopGifts or {}) do
        local key = gift and (gift.location or gift.item)
        if not alreadyGone(key) and sectorReached(gift) then
            return offerCopy(gift)
        end
    end
    return nil
end

function apShopGiftGiveNext()
    local gift = apShopGiftPeekNext()
    if gift == nil then
        giftLog("no gift to give: everything is already gone")
        return nil
    end

    if gift.location and _G.apSendCheck then
        if _G.apSendCheck(gift.location, gift.item) == false then
            giftLog("gift already sent, nothing to give: " .. tostring(gift.location))
            return nil
        end
    end

    sold[gift.location or gift.item] = true
    giftLog(string.format("gift GIVEN by an event: %s for %s",
        tostring(gift.item), tostring(gift.slot)))
    apApplyShopGifts()
    return gift
end

function apShopGiftPeekMany(n)
    local found = {}
    for _, gift in ipairs(_G.apShopGifts or {}) do
        local key = gift and (gift.location or gift.item)
        if not alreadyGone(key) and sectorReached(gift) then
            found[#found + 1] = offerCopy(gift)
            if #found >= (n or 2) then
                break
            end
        end
    end
    return found
end

function apShopGiftGiveAt(location)
    if location == nil then
        return nil
    end
    for _, gift in ipairs(_G.apShopGifts or {}) do
        local key = gift and (gift.location or gift.item)
        if key == location and not alreadyGone(key) and sectorReached(gift) then
            if gift.location and _G.apSendCheck then
                if _G.apSendCheck(gift.location, gift.item) == false then
                    giftLog("gift already sent: " .. tostring(gift.location))
                    return nil
                end
            end
            sold[key] = true
            giftLog(string.format("gift CHOSEN by the player: %s for %s",
                tostring(gift.item), tostring(gift.slot)))
            apApplyShopGifts()
            return offerCopy(gift)
        end
    end
    giftLog("gift not found or already gone: " .. tostring(location))
    return nil
end

function apShopGiftsStatus()
    giftLog("Archipelago shop: " .. #_G.apShopGifts .. " gift(s) configured")
    for index, blueprintName in ipairs(GIFT_BLUEPRINTS) do
        local gift = assignment[blueprintName]
        local desc = giftDesc(blueprintName)
        giftLog(string.format("  %s: %s | displays \"%s\"",
            blueprintName,
            gift and (tostring(gift.item) .. " -> " .. tostring(gift.slot)) or "(empty)",
            desc and tostring(desc.title.data) or "?"))
    end
end

giftLog("Archipelago shop module loaded (console: LUA apShopGiftsStatus())")

-- A package of the AP STORE is a weapon to FTL, so its bubble would list the weapon stats of the placeholder (damage 0,
-- cooldown 99): they mean nothing, so the bubble only says what the package is.
local function isPackage(bp)
    local ok, name = pcall(function() return tostring(bp.name) end)
    return ok and name:match("^AP_GIFT_%d+$") ~= nil
end

script.on_internal_event(Defines.InternalEvents.WEAPON_STATBOX, function(bp, stats)
    if isPackage(bp) then
        return Defines.Chain.CONTINUE, ""
    end
    return Defines.Chain.CONTINUE, stats
end)

script.on_internal_event(Defines.InternalEvents.WEAPON_DESCBOX, function(bp, text)
    if isPackage(bp) then
        local ok, desc = pcall(function() return tostring(bp.desc.description:GetText()) end)
        if not ok or desc == "" then
            ok, desc = pcall(function() return tostring(bp.desc.description.data) end)
        end
        if ok and desc ~= nil and desc ~= "" then
            return Defines.Chain.CONTINUE, desc
        end
    end
    return Defines.Chain.CONTINUE, text
end)
