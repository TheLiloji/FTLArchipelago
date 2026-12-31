test("network: a check made with no seed loaded is not kept for later", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    apNetResetForTesting()
    _G.apNetState.connected = false
    sim.clearLog()

    equals(apSendCheck("PLAYER_SHIP_HARD:sector:3", "Sector 3"), false, "with no seed, nothing is recorded")
    equals(apPendingCheckCount(), 0, "and nothing waits for a connection")

    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({
        seed_hash = "AUDIT",
        loc = { ["PLAYER_SHIP_HARD:sector:3"] = "Kestrel Cruiser A: Reach sector 3" },
    }) })
    sim.net.connected = true
    sim.tick(1)

    local wasSent = false
    for _, call in ipairs(sim.net.calls) do
        if call[1] == "SendCheck" then wasSent = true end
    end
    check(not wasSent, "connecting later sends nothing from that seedless moment")

    apNetResetForTesting()
    apForgetChecksForTesting()
end)

test("shop: a refused package refunds the displayed price, even with no price from the network", function()
    sim.startRun(true)
    apShopGiftsConfigure({
        { slot = "Berserker", item = "Seashell", location = "already:1" },
    })
    local shownPrice = sim.rarityFor("AP_GIFT_1", 0).cost
    check(shownPrice > 0, "the box shows a price")
    local before = sim.player.currentScrap
    local restore = stub("apSendCheck", function() return false end)

    sim.buy("AP_GIFT_1")
    sim.tick(60)
    restore()

    equals(sim.player.currentScrap, before + shownPrice,
        "the player gets back exactly what FTL took")
end)

test("shop: a package bought with no room aboard still sends its check", function()
    sim.startRun(true)
    apNetResetForTesting()
    apShopGiftsConfigure({
        { slot = "Berserker", item = "Seashell", location = "full:1" },
    })
    local sent = nil
    local restore = stub("apSendCheck", function(location) sent = location; return true end)
    sim.netEvent("package_bought", { name = "AP_GIFT_1" })
    sim.tick(60)
    restore()
    equals(sent, "full:1", "the module kept it off the ship, the shop sends it all the same")
end)

test("seed: changing seed gives shops back what the old one had removed", function()
    _G.apInventory = { ships = {}, shopAvailability = {} }
    sim.rarityFor("BEAM_2", 4)
    applySeed({ seed_hash = "OLD",
                shop = { mode = "locked", deliver = false, baseline = { "BEAM_2" } } })
    equals(sim.net.shopLocks.BEAM_2, true, "locked by the first seed")

    applySeed({ seed_hash = "NEW",
                shop = { mode = "locked", deliver = false, baseline = {} } })
    check(sim.net.shopLocks.BEAM_2 == nil,
        "the new seed doesn't lock it: it's back on the shelf")
end)

test("event: the relay with no package returns the scrap it took", function()
    sim.startRun(true)
    apShopGiftsConfigure({})
    sim.player.currentScrap = 40
    sim.openChoiceBox("AP_EVT_PACKAGE")
    sim.player.currentScrap = 25
    sim.clearLog()

    playBranch("AP_EVT_PACKAGE_A")

    equals(sim.player.currentScrap, 40, "the 15 taken by the game are returned")
    check(shownKey("event.gift.nothing", { scrap = 15 }), "and the player knows how much")
end)

test("event: the relay never returns more than the player had", function()
    sim.startRun(true)
    apShopGiftsConfigure({})
    sim.player.currentScrap = 6
    sim.openChoiceBox("AP_EVT_PACKAGE")
    sim.player.currentScrap = 0

    playBranch("AP_EVT_PACKAGE_A")

    equals(sim.player.currentScrap, 6, "it had 6, it gets back 6, not 15")
end)

test("event: the relay that actually ships a package keeps its 15", function()
    sim.startRun(true)
    _G.apShopSlotCount = 2
    twoGifts()
    sim.player.currentScrap = 40
    sim.openChoiceBox("AP_EVT_PACKAGE")
    sim.player.currentScrap = 25
    local restore = stub("apSendCheck", function() return true end)

    playBranch("AP_EVT_PACKAGE_A")
    restore()

    equals(sim.player.currentScrap, 25, "the service was rendered, the price stays paid")
end)

test("reset: a failed erase does not forget the seed", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.durable = { ap_seed_tag = "4242", ap_items_done = "7" }
    sim.net.last = { uri = "", slot = "" }
    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })

    sim.quitCalled = false
    sim.renderMenu()
    local restore = stub("apNetRequestProfileReset", function() return false end)
    for y = 150, 400 do
        sim.click(640 - 200, y)
        if not apSeedChangeLeftovers() then break end
    end
    restore()

    equals(sim.durable["ap_seed_tag"], "4242", "nothing was erased: the fingerprint stays")
    equals(sim.durable["ap_items_done"], "7", "and so does the received items counter")
    check(not sim.quitCalled, "and the game doesn't close for nothing")
    sim.durable = {}
end)

test("filler: an item that cannot be delivered does not block the counter for the following ones", function()
    apNetResetForTesting()
    sim.durable = {}
    sim.startRun(true)

    apQueueItem({ kind = "filler", res = "nonexistent_resource", n = 1, index = 0 })
    apQueueItem({ kind = "filler", res = "scrap", n = 5, index = 1 })
    apQueueItem({ kind = "filler", res = "scrap", n = 5, index = 2 })
    drain()

    equals(sim.durable["ap_items_done_0"], "3",
        "all three are processed: otherwise scrap and fuel would come back on every launch")
    sim.durable = {}
end)

test("event: the zoltan tithe deposits nothing when the seed has EnergyLink disabled", function()
    apEnergyLinkConfigure({ enabled = false })
    sim.startRun(true)
    sim.clearLog()
    local deposits = 0
    local restore = stub("apNetEnergyLinkDeposit", function() deposits = deposits + 1; return true end)

    playBranch("AP_EVT_ZOLTAN_TITHE_A")
    restore()

    equals(deposits, 0, "no deposit goes to the server")
    check(not shownKey("event.link.fed"), "and we don't pretend to have paid into the link")
end)

test("event: the zoltan tithe does deposit when EnergyLink is active", function()
    apEnergyLinkConfigure({ enabled = true })
    sim.startRun(true)
    sim.clearLog()
    local deposits = 0
    local restore = stub("apNetEnergyLinkDeposit", function() deposits = deposits + 1; return true end)

    playBranch("AP_EVT_ZOLTAN_TITHE_A")
    restore()

    equals(deposits, 1, "the deposit goes through")
    check(shownKey("event.link.fed"), "and the player knows it")
end)

test("language: a received trap says its name AND what it does, in the player's language", function()
    sim.gameLanguage = "fr"
    sim.startRun(true)
    sim.clearLog()

    apQueueItem({ kind = "trap", eff = "breach", display = "Breach Trap" })
    drain()

    check(sim.shown("Breach Trap"), "the item's name stays the one from Archipelago")
    check(sim.shown(apT("trap.breach")), "and the translated sentence says what just happened")
    sim.gameLanguage = ""
end)

test("shop: a refused system refunds what the player actually paid", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.jumpArrive()
    sim.setStore(true)
    sim.player.currentScrap = 200
    sim.tick(1)

    sim.player.currentScrap = 80
    sim.constructSystem("cloaking", 0, 150)
    sim.tick(5)

    equals(sim.player.currentScrap, 200,
        "the shop took 120, not the blueprint's 150: 120 is returned")
end)

test("shop: a refused Drone Control takes back its free drone and leaves the player's own", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.drones = nil
    sim.droneBlueprints.DEFENSE_1 = true
    sim.droneBlueprints.COMBAT_1 = true
    sim.cargo = { "DEFENSE_1", "COMBAT_1" }
    sim.jumpArrive()
    sim.setStore(true)
    sim.player.currentScrap = 200
    sim.tick(1)

    -- The game sells Drone Control with a free drone, here one more Defense I.
    sim.player.currentScrap = 125
    sim.cargo[#sim.cargo + 1] = "DEFENSE_1"
    sim.constructSystem("drones", 0, 50)
    sim.tick(5)

    equals(#sim.player._removed, 1, "Drone Control is refused")
    equals(table.concat(sim.cargo, ","), "COMBAT_1,DEFENSE_1", "the free drone is gone, the two held before stay")
    equals(sim.player.currentScrap, 200, "the whole price comes back")
    check(sim.logged("DEFENSE_1 that came with the refused drones taken back"), "and the log says so")
end)

test("shop: a refused clone bay gives back the medbay the purchase replaced", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.clonebay = nil
    sim.player._systemsHeld = { [5] = true }
    sim.jumpArrive()
    sim.setStore(true)
    sim.tick(1)

    -- Like the game, putting a system aboard builds it, which the guard sees.
    local addSystem = sim.player.AddSystem
    sim.player.AddSystem = function(self, id)
        addSystem(self, id)
        if id == 5 then sim.constructSystem("medbay", 0, 0) end
    end
    -- The game swaps them: the medbay goes as the clone bay comes in.
    sim.player._systemsHeld[5] = nil
    sim.constructSystem("clonebay", 0, 70)
    sim.tick(5)
    sim.player.AddSystem = addSystem

    equals(#sim.player._removed, 1, "only the clone bay is refused, not the medbay put back")
    check(sim.player:HasSystem(5), "the medbay is back aboard")
    check(sim.logged("medbay put back"), "and the log says so")
    sim.player._systemsHeld = nil
end)

test("event: a level sold for scrap on a system at its Archipelago cap is cancelled, the scrap kept", function()
    sim.startRun(true)
    sim.jumpArrive()
    local shields = { powerState = { first = 2, second = 2 }, maxLevel = 2 }
    sim.player._systemsHeld = { [0] = true }
    local getSystem = sim.player.GetSystem
    sim.player.GetSystem = function(_, id) return id == 0 and shields or nil end
    sim.clearLog()

    local stuff = { upgradeId = 0, upgradeAmount = 1, scrap = -40 }
    sim.openChoiceBox("UPGRADE_TRADE", 1, stuff)
    equals(stuff.upgradeAmount, 0, "no level is given past the cap")
    equals(stuff.scrap, 0, "and the 40 scrap are not taken")
    check(shownKey("system.upgrade_locked.refunded",
        { name = apSystemLabel("shields"), level = 2, refund = 40 }), "the player is told why")

    shields.maxLevel = 4
    stuff = { upgradeId = 0, upgradeAmount = 1, scrap = -40 }
    sim.openChoiceBox("UPGRADE_TRADE", 1, stuff)
    equals(stuff.upgradeAmount, 1, "below the cap, the trade goes through")
    equals(stuff.scrap, -40, "and costs its price")
    sim.player._systemsHeld = nil
    sim.player.GetSystem = getSystem
end)

test("home screen: TAB in the connection form does not open the dashboard", function()
    sim.started = false
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.keyDown(Defines.SDL.KEY_TAB)

    sim.startRun(true)
    sim.renderGui()
    check(not sim.drawnText(apUi.upper(apT("dash.close"))),
        "three TABs to move between fields don't leave the panel open in a run")

    sim.keyDown(Defines.SDL.KEY_TAB)
    sim.renderGui()
    check(sim.drawnText(apUi.upper(apT("dash.close"))), "in a run, TAB does open the panel")
    sim.keyDown(Defines.SDL.KEY_TAB)
end)

test("language: the goal progress text agrees correctly in all six languages", function()
    local forbidden = {
        fr = { "1 victoires", "0 victoires sur 1" },
        it = { "1 vittorie" },
        en = { "1 victories" },
    }
    for _, code in ipairs({ "fr", "en", "de", "es", "it", "pt" }) do
        apLangResolve(code)
        for _, case in ipairs({ { 1, 5 }, { 0, 5 }, { 3, 5 }, { 1, 1 }, { 0, 1 } }) do
            local done, total = case[1], case[2]
            for _, key in ipairs({ "hud.goal.progress", "hud.goal.done" }) do
                local text = apT(key, { done = done, total = total, n = total })
                for _, mistake in ipairs(forbidden[code] or {}) do
                    check(not text:find(mistake, 1, true),
                        code .. ": \"" .. text .. "\" contains \"" .. mistake .. "\"")
                end
            end
        end
    end
    apLangResolve(nil)
end)

test("seed: on a real server, changing seed resets the checks to zero", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    sim.durable = {}
    sim.unlocked = {}
    _G.apInventory = { ships = {}, shopAvailability = {} }
    _G.apNetState.connected = true

    applySeed({ seed_hash = "FIRST", loc = { ["PLAYER_SHIP_HARD:sector:3"] = "K3" } })
    apSendCheck("PLAYER_SHIP_HARD:sector:3", "Sector 3")
    equals(apCheckCount().sent, 1, "a check made on the first seed")

    applySeed({ seed_hash = "SECOND", loc = { ["PLAYER_SHIP_HARD:sector:3"] = "K3" } })
    equals(apCheckCount().sent, 0,
        "the second seed starts fresh, otherwise its checks would be assumed already done")
    _G.apNetState.connected = false
end)

local function oxygen()
    local list = sim.player.vSystemList
    for i = 0, list:size() - 1 do
        if list[i].name == "oxygen" then return list[i] end
    end
    return nil
end

test("cap: with no progressive upgrades, systems level up like in the base game", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ system_caps = false })
    sim.startRun(true)
    apApplySystemRules()
    equals(oxygen().maxLevel, 3,
        "oxygen keeps its base game maximum: with no progressive item, nobody would unlock it")
end)

test("cap: with progressive upgrades, the cap stays at what Archipelago delivered", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({})
    sim.startRun(true)
    apApplySystemRules()
    equals(oxygen().maxLevel, 1, "nothing received: oxygen stays at the ship's level")
end)

test("cap: a blueprint allows the purchase without consuming an upgrade", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" } })
    sim.startRun(true)
    apQueueItem({ kind = "cap", sys = "teleporter", n = 0, display = "Teleporter blueprint" })
    drain()
    equals(_G.apInventory.systemCaps.teleporter, 1, "the blueprint opens level 1, not level 2")
    for _ = 1, 2 do
        apQueueItem({ kind = "cap", sys = "teleporter", n = 1, display = "Progressive Teleporter" })
    end
    drain()
    equals(_G.apInventory.systemCaps.teleporter, 3,
        "blueprint then two upgrades: exactly the teleporter's maximum, nothing wasted")
end)

test("free upgrades: a received level is installed at once, no store needed", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" }, options = { free_upgrades = 1 } })
    sim.startRun(true)
    apApplySystemRules()
    local start = oxygen().powerState.second
    apQueueItem({ kind = "cap", sys = "oxygen", n = 1, display = "Progressive Oxygen" })
    drain()
    apApplySystemRules()
    equals(oxygen().powerState.second, start + 1, "the oxygen level Archipelago gave is already installed")
    oxygen().powerState.second, oxygen().maxLevel = start, 3 -- a new run comes with a fresh ship
    sim.startRun(true)
    apApplySystemRules()
    equals(oxygen().powerState.second, start + 1, "and again at the start of the next run")
end)

test("free upgrades: off, a received level only allows the purchase", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" } })
    sim.startRun(true)
    apApplySystemRules()
    local start = oxygen().powerState.second
    apQueueItem({ kind = "cap", sys = "oxygen", n = 1, display = "Progressive Oxygen" })
    drain()
    apApplySystemRules()
    equals(oxygen().powerState.second, start, "nothing installed by itself")
    equals(oxygen().maxLevel, start + 1, "but the level can be bought")
end)

test("free upgrades: with no progressive upgrades in the seed, nothing is given for free", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ system_caps = false, options = { free_upgrades = 1 } })
    sim.startRun(true)
    apApplySystemRules()
    equals(oxygen().powerState.second, 1, "without caps every level would be free: the option does nothing")
end)

local function withTeleporterPlace()
    sim.hullPlaces = { [9] = true, [10] = true }
    _G.apInventory = { ships = {}, systemCaps = {}, blueprints = {}, startingUpgrades = {}, shopAvailability = {} }
end

test("system install: at the start of a run, a system whose blueprint came in is put aboard", function()
    withTeleporterPlace()
    applySeed({ kinds = { "cap" }, options = { system_install = 1 } })
    apQueueItem({ kind = "cap", sys = "teleporter", n = 0, display = "Teleporter blueprint" })
    drain()
    sim.startRun(true)
    check(sim.player:HasSystem(9), "the teleporter is aboard from the first beacon")
    check(not sim.player:HasSystem(10), "cloaking, with no blueprint, is not")
    check(sim.shown("Teleporter"), "the player is told")
    sim.hullPlaces = nil
end)

test("system install: a level received without the blueprint puts nothing aboard and allows no purchase", function()
    withTeleporterPlace()
    applySeed({ kinds = { "cap" }, options = { system_install = 1 } })
    apQueueItem({ kind = "cap", sys = "teleporter", n = 1, display = "Progressive Teleporter" })
    drain()
    sim.startRun(true)
    check(not sim.player:HasSystem(9), "no teleporter aboard without its blueprint")
    sim.jumpArrive()
    sim.setStore(true)
    sim.tick(1)
    sim.constructSystem("teleporter", 0, 90)
    sim.tick(5)
    equals(#sim.player._removed, 1, "and a store purchase is still refused")
    sim.setStore(false)
    sim.hullPlaces = nil
end)

test("system install: a head start raises a system put aboard at the run start once, not twice", function()
    withTeleporterPlace()
    applySeed({ kinds = { "cap" }, options = { system_install = 1 } })
    local added
    local addSystem = sim.player.AddSystem
    local makeTeleporter = function()
        local system = { name = "teleporter", _shipObj = { iShipId = 0 }, bpCost = 0,
            powerState = { first = 1, second = 1 }, maxLevel = 3, healthState = { first = 2, second = 2 },
            iSystemType = 9, roomId = 0, AddDamage = function() end }
        system.UpgradeSystem = function(self, amount)
            local before = self.powerState.second
            self.powerState.second = math.min(self.maxLevel, before + amount)
            return self.powerState.second > before
        end
        return system
    end
    apQueueItem({ kind = "cap", sys = "teleporter", n = 0, display = "Teleporter blueprint" })
    apQueueItem({ kind = "start", sys = "teleporter", n = 1, display = "Head Start: Teleporter" })
    drain()
    sim.player.AddSystem = function(self, id)
        addSystem(self, id)
        if id == 9 then
            added = makeTeleporter()
            self.vSystemList:push_back(added)
        end
        return 1
    end
    sim.startRun(true)
    sim.player.AddSystem = addSystem
    check(added ~= nil, "the teleporter is put aboard")
    equals(added.powerState.second, 2, "the head start gives it level 2")
    equals(added.maxLevel, 2, "and the store can sell no level above: blueprint + head start, counted once")
    sim.hullPlaces = nil
end)

test("system install: no place in the hull, nothing is forced aboard", function()
    withTeleporterPlace()
    sim.hullPlaces = {}
    applySeed({ kinds = { "cap" }, options = { system_install = 1 } })
    apQueueItem({ kind = "cap", sys = "teleporter", n = 0, display = "Teleporter blueprint" })
    drain()
    sim.startRun(true)
    check(not sim.player:HasSystem(9), "a ship without a teleporter room gets no teleporter")
    sim.hullPlaces = nil
end)

test("system install: immediately, a blueprint received mid-run is put aboard", function()
    withTeleporterPlace()
    applySeed({ kinds = { "cap" }, options = { system_install = 2 } })
    sim.startRun(true)
    sim.jumpArrive()
    apQueueItem({ kind = "cap", sys = "teleporter", n = 0, display = "Teleporter blueprint" })
    drain()
    sim.tick(61)
    check(sim.player:HasSystem(9), "the teleporter comes aboard during the run")
    sim.hullPlaces = nil
end)

test("system install: the default keeps the store as the only way", function()
    withTeleporterPlace()
    applySeed({ kinds = { "cap" } })
    sim.startRun(true)
    sim.jumpArrive()
    apQueueItem({ kind = "cap", sys = "teleporter", n = 0, display = "Teleporter blueprint" })
    drain()
    sim.tick(61)
    sim.startRun(true)
    check(not sim.player:HasSystem(9), "nothing put aboard without the option")
    sim.hullPlaces = nil
end)

test("run start scrap: a share of every scrap item received comes back at each new run", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "filler" }, options = { run_start_scrap = 25 } })
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap", isReplay = true })
    drain()
    equals(apRunStartScrap(), 10, "25% of the 40 scrap of the seed, a replayed item counting too")
    apInventoryMarkSynced()
    local before = sim.player.currentScrap
    sim.startRun(true)
    sim.tick(1)
    equals(sim.player.currentScrap - before, 10, "given at the start of the next run")
    check(sim.shown("+10"), "the player is told")
    before = sim.player.currentScrap
    sim.tick(60)
    equals(sim.player.currentScrap, before, "once")
    sim.startRun(false)
    sim.tick(60)
    equals(sim.player.currentScrap, before, "not again when a saved run is continued")
end)

test("run start scrap: a run started before the items are all in gets its scrap once they are", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "filler" }, options = { run_start_scrap = 50 } })
    apInventoryClear()
    sim.startRun(true)
    local before = sim.player.currentScrap
    sim.tick(60)
    equals(sim.player.currentScrap, before, "the replay is not in yet: nothing")
    apQueueItem({ kind = "filler", res = "scrap", n = 30, display = "30 Scrap", isReplay = true })
    apInventoryMarkSynced()
    sim.tick(60)
    equals(sim.player.currentScrap - before, 15, "half of the 30 scrap of the seed, once the replay is in")
end)

test("run start scrap: off by default", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "filler" } })
    apQueueItem({ kind = "filler", res = "scrap", n = 50, display = "50 Scrap", isReplay = true })
    equals(apRunStartScrap(), 0, "nothing without the option")
end)

test("Multiverse: the run start scrap and the scrap waiting come after the start event that wipes scrap", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "filler" }, options = { run_start_scrap = 50 } })
    apQueueItem({ kind = "filler", res = "scrap", n = 40, display = "40 Scrap", isReplay = true })
    apInventoryMarkSynced()
    sim.holdStartEvent = true
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    sim.tick(240)
    equals(sim.player.currentScrap, 0, "nothing before Multiverse's start event")
    sim.gameEvent(_G.apStartWipeEvent)
    sim.tick(240)
    equals(sim.player.currentScrap, 30 + 20, "half of the 60 scrap of the seed, and the 20 that waited")
end)

test("Multiverse: a start without the wiping event is not held back past the first jump", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "filler" } })
    apInventoryMarkSynced()
    sim.holdStartEvent = true
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    sim.tick(240)
    equals(sim.player.currentScrap, 0, "held back at the start beacon")
    check(shownKey("item.wait_first_jump", { n = 1 }), "and the player is told the items wait for the first jump")
    sim.jumpArrive()
    sim.tick(240)
    equals(sim.player.currentScrap, 20, "given after the first jump")
end)

test("Multiverse: a run continued at the start beacon with no fuel left gets its items at once", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "filler" } })
    apInventoryMarkSynced()
    sim.holdStartEvent = true
    sim.startRun(true)
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    sim.tick(240)
    equals(sim.player.currentScrap, 0, "held back while the ship still has its fuel")
    sim.player.fuel_count = 0
    sim.tick(240)
    equals(sim.player.currentScrap, 0, "a new run's tank is empty before the start event: still held back")
    sim.startRun(false)
    sim.player.fuel_count = 0
    apQueueItem({ kind = "filler", res = "fuel", n = 3, display = "Fuel Cache" })
    sim.tick(240)
    equals(sim.player.fuel_count, 3, "continued with no fuel: the start event already took it, the fuel comes")
    equals(sim.player.currentScrap, 20, "and the scrap that waited")
end)

local function fightSeed(percent)
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["PLAYER_SHIP_HARD:fight:1"] = "Kestrel Cruiser: Fight 1 won",
                        ["PLAYER_SHIP_HARD:fight:2"] = "Kestrel Cruiser: Fight 2 won" },
                options = { combat_check_scrap = percent } })
    sim.startRun(true)
    sim.jumpArrive()
end

local function winFight(scrap)
    sim.enemy = sim.makeShip(1)
    sim.enemy:DamageHull(100)
    local event = { stuff = { scrap = scrap, fuel = 2, missiles = 1 } }
    fire("PRE_CREATE_CHOICEBOX", event)
    return event
end

test("combat checks: the first fights won in a run send their checks, with less scrap", function()
    fightSeed(50)
    local event = winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "fight 1 won sends its check")
    equals(event.stuff.scrap, 15, "half the scrap is kept")
    equals(event.stuff.fuel, 2, "fuel and missiles stay")
    winFight(30)
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:2"), "a second box at the same beacon is the same fight")
    sim.jumpArrive()
    winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:2"), "the next beacon's fight is fight 2")
    sim.jumpArrive()
    local third = winFight(30)
    equals(third.stuff.scrap, 30, "a fight beyond the seed's checks keeps its full scrap")
    sim.enemy = nil
end)

test("combat checks: fights won before a crash, never received by the server, go out once connected", function()
    fightSeed(50)
    sim.runVariables.ap_fights_won = 2
    local sentNames = {}
    local restoreSend = stub("apNetSendCheck", function(name) sentNames[#sentNames + 1] = name return true end)
    local restoreNet = stub("apNetConnected", function() return false end)
    sim.jumpArrive()
    equals(#sentNames, 0, "offline: nothing to send yet")
    restoreNet()
    restoreNet = stub("apNetConnected", function() return true end)
    sim.jumpArrive()
    equals(#sentNames, 2, "both fights the save counted go out")
    sim.jumpArrive()
    restoreNet()
    restoreSend()
    equals(#sentNames, 2, "and only once")
end)

test("combat checks: after a crash, a continued run sends its missing fights without waiting for a jump", function()
    fightSeed(50)
    local sentNames = {}
    local restoreSend = stub("apNetSendCheck", function(name) sentNames[#sentNames + 1] = name return true end)
    local restoreNet = stub("apNetConnected", function() return true end)
    apForgetChecksForTesting()
    sim.startRun(false)
    sim.runVariables.ap_fights_won = 2
    sim.tick(90)
    restoreNet()
    restoreSend()
    equals(#sentNames, 2, "both fights go out a moment after Continue")
end)

test("combat checks per sector: each sector counts its own fights from 1", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["PLAYER_SHIP_HARD:sfight:1:1"] = "Kestrel Cruiser: Sector 1 fight 1 won",
                        ["PLAYER_SHIP_HARD:sfight:1:2"] = "Kestrel Cruiser: Sector 1 fight 2 won",
                        ["PLAYER_SHIP_HARD:sfight:2:1"] = "Kestrel Cruiser: Sector 2 fight 1 won" },
                options = { combat_check_scrap = 50, combat_checks_mode = 1 } })
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sim.jumpArrive()
    winFight(30)
    sim.jumpArrive()
    winFight(30)
    sim.jumpArrive()
    local third = winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:sfight:1:2"), "the second fight of sector 1")
    equals(third.stuff.scrap, 30, "a third fight in sector 1 sends nothing: full scrap")
    sim.starMap.worldLevel = 1
    sim.jumpArrive()
    winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:sfight:2:1"), "sector 2 starts again from fight 1")
    sim.starMap.worldLevel = 0
    sim.enemy = nil
end)

test("combat checks cumulative: fights add up across runs, sector 1 left out", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ seed_hash = "CUMUL", loc = { ["PLAYER_SHIP_HARD:fight:1"] = "Kestrel Cruiser: Fight 1 won",
                        ["PLAYER_SHIP_HARD:fight:2"] = "Kestrel Cruiser: Fight 2 won" },
                options = { combat_checks_mode = 2 } })
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sim.jumpArrive()
    winFight(30)
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "a fight in sector 1 does not count")
    sim.starMap.worldLevel = 1
    sim.jumpArrive()
    winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "the first fight of sector 2 is fight 1")
    sim.startRun(true)
    sim.starMap.worldLevel = 1
    sim.jumpArrive()
    winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:2"), "a new run goes on from fight 2")
    equals(apCombatFightsTotal("PLAYER_SHIP_HARD"), 2, "two fights counted for the Kestrel")
    sim.starMap.worldLevel = 0
    sim.enemy = nil
end)

test("combat checks: a new run counts from fight 1 again, and an already sent check costs nothing", function()
    fightSeed(50)
    winFight(30)
    sim.startRun(true)
    sim.jumpArrive()
    local event = winFight(30)
    equals(event.stuff.scrap, 30, "fight 1 was already sent: full scrap")
    sim.enemy = nil
end)

test("combat checks: the game's float run variable still gives a whole fight number", function()
    fightSeed(50)
    sim.runVariables.ap_fights_won = 1.0
    winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:2"), "fight 2, not fight 2.0")
    sim.enemy = nil
end)

test("combat checks: the dashboard knows when the next fight sends a check", function()
    fightSeed(50)
    local status = apCombatStatus()
    equals(status.total, 2, "two fight checks in the seed for the Kestrel")
    check(status.nextSends, "fight 1 is still due")
    winFight(30)
    sim.jumpArrive()
    winFight(30)
    status = apCombatStatus()
    equals(status.left, 0, "both sent")
    check(not status.nextSends, "a third fight sends nothing")
    sim.enemy = nil
end)

local function livingEnemy(hostile)
    sim.enemy = sim.makeShip(1)
    sim.enemy._targetable.hostile = hostile
    sim.enemy.vCrewList = sim.vector({ sim.makeCrew("Rebel", "human", 1) })
    sim.tick(1)
end

test("combat checks: a surrender offered is not a won fight yet", function()
    fightSeed(50)
    livingEnemy(true)
    fire("PRE_CREATE_CHOICEBOX", { stuff = { scrap = 10 } })
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "nothing sent while the enemy lives")
    sim.enemy = nil
end)

test("combat checks: an accepted surrender is a won fight, with less scrap", function()
    fightSeed(50)
    livingEnemy(true)
    sim.enemy._targetable.hostile = false
    local event = { stuff = { scrap = 30 } }
    fire("PRE_CREATE_CHOICEBOX", event)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "the enemy gave up: fight 1 won")
    equals(event.stuff.scrap, 15, "the surrender's reward is cut like any fight's")
    sim.enemy = nil
end)

test("combat checks: an enemy that stops fighting without a reward box still counts", function()
    fightSeed(50)
    livingEnemy(true)
    sim.enemy._targetable.hostile = false
    sim.tick(1)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "peace made after a fight: fight 1 won")
    sim.enemy = nil
end)

test("combat checks: an enemy that jumps away was not beaten", function()
    fightSeed(50)
    livingEnemy(true)
    sim.enemy.bJumping = true
    sim.tick(1)
    sim.enemy._targetable.hostile = false
    sim.tick(1)
    fire("PRE_CREATE_CHOICEBOX", { stuff = { scrap = 10 } })
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "it escaped: no fight won")
    sim.jumpArrive()
    winFight(30)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "the next beacon's fight still counts")
    sim.enemy = nil
end)

test("combat checks: a dead crew counts, whatever drone or hologram they leave behind", function()
    fightSeed(50)
    livingEnemy(true)
    local drone = sim.makeCrew("Combat drone", "battle", 1)
    drone.IsDrone = function() return true end
    local hologram = sim.makeCrew("Hologram", "zoltan_osmian_hologram", 1)
    hologram.extend.noSlot = true
    sim.enemy.vCrewList = sim.vector({ sim.makeCrew("Rebel", "human", 1), drone, hologram })
    sim.enemy.vCrewList[0].bDead = true
    local event = { stuff = { scrap = 30 } }
    fire("PRE_CREATE_CHOICEBOX", event)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "the crew is dead: fight 1 won")
    equals(event.stuff.scrap, 15, "with the usual scrap cut")
    sim.enemy = nil
end)

test("combat checks: a dead crew still counts when no reward box comes", function()
    fightSeed(50)
    livingEnemy(true)
    sim.enemy.vCrewList[0].bDead = true
    sim.tick(60)
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "the box gets a moment to come first")
    sim.tick(200)
    check(apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "then the fight counts on its own")
    sim.enemy = nil
end)

test("combat checks: a boarder of theirs still alive on our ship keeps the fight going", function()
    fightSeed(50)
    livingEnemy(true)
    sim.enemy.vCrewList[0].bDead = true
    sim.player.vCrewList:push_back(sim.makeCrew("Boarder", "mantis", 1))
    fire("PRE_CREATE_CHOICEBOX", { stuff = { scrap = 10 } })
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "one of them is still fighting aboard")
    table.remove(sim.player.vCrewList._store)
    sim.enemy = nil
end)

test("combat checks: a ship that was never hostile is not a fight", function()
    fightSeed(50)
    livingEnemy(false)
    fire("PRE_CREATE_CHOICEBOX", { stuff = { scrap = 10 } })
    sim.tick(1)
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "a trader or a quest giver sends nothing")
    sim.jumpArrive()
    livingEnemy(true)
    sim.jumpArrive()
    livingEnemy(false)
    check(not apCheckAlreadySent("PLAYER_SHIP_HARD:fight:1"), "nor does a hostile ship met at the beacon before")
    sim.enemy = nil
end)

test("shop: with no blueprints in the seed, every system can be bought", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ system_blueprints = false })
    sim.startRun(true)
    sim.jumpArrive()
    sim.setStore(true)
    sim.player.currentScrap = 100
    sim.tick(1)
    sim.clearLog()

    sim.constructSystem("cloaking", 0, 80)
    sim.tick(5)

    equals(#sim.player._removed, 0, "the purchased system stays aboard")
    check(not shownKey("system.locked", { name = apSystemLabel("cloaking") }), "and no refusal is announced")
end)

test("contract: malformed slot_data is refused cleanly instead of half-crashing", function()
    for _, field in ipairs({ "kinds", "kinds_required", "items", "loc", "caps", "goal", "shop" }) do
        apContractResetForTesting()
        sim.clearLog()
        local seed = slotData({})
        seed[field] = "not a table"
        local ok, accepted = pcall(apApplySlotData, seed)
        check(ok, field .. ": no Lua error bubbles up")
        equals(accepted, false, field .. ": the seed is refused")
        check(shownKey("contract.refused", { reason = apT("contract.reason.malformed", { field = field }) }),
            field .. ": and the player knows which field is at fault")
    end
end)

local function lastTags()
    local tags = nil
    for _, call in ipairs(sim.net.calls) do
        if call[1] == "SetTags" then tags = call.tags end
    end
    return tags
end

test("network: the server only learns the links the seed activates", function()
    apContractResetForTesting()
    apNetResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.net.connected = true
    sim.netEvent("connected", { name = "Navigator", extra = slotData({
        seed_hash = "LINKS",
        links = {
            death = { enabled = true, trigger = "run_lost", effect = "crew_member" },
            energy = { enabled = false },
            trap = { enabled = false },
        },
    }) })
    sim.tick(1)

    local tags = lastTags()
    check(tags ~= nil, "tags are announced after the seed is read")
    equals(table.concat(tags or {}, ","), "DeathLink",
        "DeathLink active, TrapLink off: we don't receive other players' traps")
end)

test("solo: the Solo Mode button really starts solo mode, even with an active field", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apSoloResetForTesting()
    sim.renderMenu()
    local started = 0
    local restore = stub("apSoloStart", function() started = started + 1 end)
    local solo = apConnectAreaForTesting("solo")
    sim.click(solo.x + 4, solo.y + 6)
    restore()
    equals(started, 1, "a click on the button starts solo mode")

    sim.type("s")
    check(not _G.apSoloEnabled, "while the S key itself goes into the input field")
end)

test("network: the first encrypted attempt failing does not make a responding server look unreachable", function()
    sim.startRun(true)
    apNetResetForTesting()
    apNetConnect("localhost:38281", "Navigator", "")
    sim.clearLog()

    sim.netEvent("error", { name = "unreachable", extra = "TLS handshake failed" })
    sim.tick(30)
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ seed_hash = "LOCAL" }) })
    sim.net.connected = true
    sim.tick(400)

    check(not shownKey("net.error.unreachable"),
        "apclientpp tries wss then ws: this first failure is not an outage")
end)

test("network: a server that worked then goes silent mid-run is not blamed on the address", function()
    sim.startRun(true)
    apNetResetForTesting()
    apNetConnect("localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ seed_hash = "LOST" }) })
    sim.net.connected = true
    sim.tick(10)
    sim.netEvent("disconnected", {})
    sim.net.connected = false
    sim.netEvent("error", { name = "unreachable", extra = "Connection refused" })
    sim.tick(400)
    check(shownKey("net.error.unreachable.lost"), "the player is told the checks wait")
    check(not shownKey("net.error.unreachable"), "not to check an address that worked")

    apNetResetForTesting()
    apNetConnect("localhost:38281", "Navigator", "")
    sim.netEvent("error", { name = "unreachable", extra = "Connection refused" })
    sim.tick(400)
    check(shownKey("net.error.unreachable"), "a server never reached still asks to check the address")
end)

test("contract: seeds from contracts 1 to 3 are accepted, contract 4 is refused", function()
    for _, case in ipairs({ { 1, true }, { 2, true }, { 3, true }, { 4, false } }) do
        apContractResetForTesting()
        local ok = apApplySlotData(slotData({ contract = case[1] }))
        equals(ok ~= false, case[2], "contract " .. case[1])
    end
end)

local function tryConnect()
    apContractResetForTesting()
    apNetResetForTesting()
    apConnectResetForTesting()
    sim.net.last = { uri = "localhost:38281", slot = "Navigator" }
    sim.renderMenu()
    equals(apConnectState().slot, "Navigator", "the slot is pre-filled")
    check(apConnectNow(), "the attempt goes out")
    equals(apConnectState().message, apT("connect.trying", { uri = "localhost:38281" }),
        "the panel announces the attempt")
end

test("network: a local server is reached without the secure attempt, and the panel still shows its address", function()
    tryConnect()
    local connect = sim.net.calls[#sim.net.calls]
    equals(connect.uri, "ws://localhost:38281", "localhost goes straight to a plain connection")
    sim.net.last = { uri = connect.uri, slot = "Navigator" }
    apConnectResetForTesting()
    sim.renderMenu()
    equals(apConnectState().uri, "localhost", "the remembered address comes back without the scheme")

    apConnectResetForTesting()
    sim.net.last = { uri = "archipelago.gg:38281", slot = "Navigator" }
    sim.renderMenu()
    apConnectNow()
    equals(sim.net.calls[#sim.net.calls].uri, "archipelago.gg:38281", "a remote server keeps the secure attempt")
    apNetResetForTesting()
end)

test("network: the panel says when the connection succeeded", function()
    tryConnect()
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ seed_hash = "OK" }) })
    sim.net.connected = true
    sim.tick(1)
    sim.renderMenu()
    equals(apConnectState().message, apT("net.connected", { slot = "Navigator" }),
        "the message goes from 'connecting to...' to the link being established")
end)

test("network: the panel says why the seed was refused", function()
    tryConnect()
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ contract = 99 }) })
    sim.net.connected = true
    sim.tick(1)
    sim.renderMenu()
    local reason = apT("contract.reason.toonew", { seed = 99, mod = 3 })
    equals(apConnectState().message, apT("contract.refused", { reason = reason }),
        "instead of staying on 'connecting to...' forever")
end)

test("network: the panel says the server refused the slot, and a new attempt clears it", function()
    tryConnect()
    sim.netEvent("error", { name = "unreachable", extra = "TLS handshake failed" })
    sim.netEvent("refused", { extra = "InvalidSlot" })
    sim.tick(600)
    sim.renderMenu()
    equals(apConnectState().message, apT("net.refused.slot"),
        "the reason stays in the panel after the notice fades")
    check(apConnectNow(), "a second attempt goes out")
    sim.tick(1)
    sim.renderMenu()
    equals(apConnectState().message, apT("connect.trying", { uri = "localhost:38281" }),
        "the old refusal does not end the new attempt")
    apNetResetForTesting()
end)

test("network: a refused seed says why and nothing else, no unknown items, no silent server", function()
    tryConnect()
    sim.clearLog()
    sim.netEvent("error", { name = "unreachable", extra = "TLS handshake failed" })
    -- Like a seed change: the refusal cuts the link inside the same event.
    local apply = _G.apApplySlotData
    _G.apApplySlotData = function(...)
        local accepted = apply(...)
        apNetDisconnect()
        sim.net.connected = false
        return accepted
    end
    sim.net.connected = true
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ contract = 99 }) })
    sim.netEvent("item", { name = "Kestrel Cruiser Key", sender = "Nina", index = 0 })
    sim.tick(600)
    _G.apApplySlotData = apply
    check(not shownKey("item.unknown", { name = "Kestrel Cruiser Key" })
        and not shownKey("item.not_in_seed", { name = "Kestrel Cruiser Key" }), "the refused seed's items are not called unknown")
    check(not shownKey("net.error.unreachable"), "the server answered, it is not said to be silent")
    apNetResetForTesting()
    apContractResetForTesting()
end)

test("notify: a burst of items gets summarized instead of overflowing the screen", function()
    apNotifyResetForTesting()
    sim.clearLog()
    for i = 1, 12 do apNotifyItem("Item " .. i, "Nina", false) end
    apNotifyFlushForTesting()
    check(shownKey("item.received.list.more", { n = 7 }), "the player reads the first five by name and that seven more came")
    check(sim.shown("Item 1, Item 2, Item 3, Item 4, Item 5"), "by name")
    check(#sim.screen <= 2, "in one line, not twelve where six would be pushed off screen")

    sim.clearLog()
    for i = 1, 2 do apNotifyItem("Item " .. i, "Nina", false) end
    apNotifyFlushForTesting()
    check(sim.shown("Item 1") and sim.shown("Item 2"), "two items are still named one by one")
end)

test("network: the dashboard says when the link is lost mid-run", function()
    applySeed({ goal = { kind = "victories", count = 3 },
                loc = { ["PLAYER_SHIP_HARD:sector:3"] = "K3" } })
    sim.startRun(true)
    _G.apNetState.connected = true
    apToggleHud()
    sim.renderGui()
    check(not sim.drawnText(apT("hud.link_lost")), "connected: nothing to report")

    _G.apNetState.connected = false
    sim.renderGui()
    check(sim.drawnText(apT("hud.link_lost")), "disconnected: the player knows their checks are waiting")
    apToggleHud()
end)

test("reset: answering yes asks the real module to erase, then closes the game", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.durable = { ap_autoconnect = "1", ap_seed_tag = "4242" }
    sim.net.resetRequested = false
    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })

    sim.quitCalled = false
    sim.renderMenu()
    for y = 150, 400 do
        sim.click(640 - 200, y)
        if sim.quitCalled then break end
    end

    equals(sim.netCalls("RequestProfileReset"), 1, "the module receives the request")
    check(apNetProfileResetRequested(), "and the mod knows it was made")
    equals(sim.netCalls("RelaunchWhenClosed"), 1, "the relaunch is requested before closing")
    check(sim.quitCalled, "then the game closes")
    sim.durable = {}
end)

local function answerYes()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.durable = { ap_autoconnect = "1", ap_seed_tag = "4242" }
    sim.net.resetRequested = false
    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })
    sim.quitCalled = false
    sim.renderMenu()
    for y = 150, 400 do
        sim.click(640 - 200, y)
        if sim.quitCalled then break end
    end
    sim.renderMenu()
end

test("reset: when the relaunch is planned, the screen says FTL restarts on its own", function()
    sim.net.relaunchPossible = true
    answerYes()
    equals(apConnectState().message, apT("reset.relaunch"), "the player has nothing to do")
    sim.durable = {}
end)

test("reset: the password typed before the relaunch is there again after it, once", function()
    sim.net.relaunchPossible = true
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.durable = { ap_autoconnect = "1", ap_seed_tag = "4242" }
    sim.net.resetRequested = false
    sim.renderMenu()
    sim.keyDown(Defines.SDL.KEY_DOWN)
    for _, key in ipairs({ Defines.SDL.KEY_s, Defines.SDL.KEY_e, Defines.SDL.KEY_c }) do sim.keyDown(key) end
    equals(apConnectState().password, "sec", "the password field took the keys")
    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })
    sim.quitCalled = false
    sim.renderMenu()
    for y = 150, 400 do
        sim.click(640 - 200, y)
        if sim.quitCalled then break end
    end
    check(sim.quitCalled, "the game closes for its relaunch")

    apConnectResetForTesting()
    sim.renderMenu()
    equals(apConnectState().password, "sec", "the relaunched game fills the password in again")
    equals(sim.durable.relaunch_password, "", "and forgets it at once")
    sim.net.relaunchPossible = nil
    sim.durable = {}
end)

test("reset: if the relaunch is impossible, the screen asks to relaunch by hand", function()
    sim.net.relaunchPossible = false
    answerYes()
    equals(apConnectState().message, apT("reset.asked"), "the player knows they have to relaunch")
    check(sim.quitCalled, "and the game closes anyway")
    sim.net.relaunchPossible = nil
    sim.durable = {}
end)

test("hooks: an error inside a game hook is logged, not swallowed", function()
    sim.clearLog()
    apTry("[AP-test] ", function() error("boom") end)
    check(sim.logged("[AP-test] error:"), "the failure shows in the log")
    check(sim.logged("boom"), "with its message")
end)

test("systems: building a system runs its hook without error, before maxLevel exists", function()
    sim.startRun(true)
    sim.clearLog()
    sim.jumpArrive()
    sim.setStore(true)
    sim.constructSystem("cloaking", 0, 90)
    sim.tick(5)
    check(not sim.logged("[AP-sys] error:"), "the hook does not read fields Hyperspace has not set yet")
end)

test("network: a reconnection to a room whose seed changed does not claim nothing was lost", function()
    apNetResetForTesting()
    apContractResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ seed_hash = "FIRST" }) })
    sim.net.connected = true
    sim.tick(1)
    sim.netEvent("disconnected", {})
    sim.net.connected = false
    sim.tick(60 * 6)
    local restoreRefuse = stub("apApplySlotData", function() return false end)
    sim.clearLog()
    sim.netEvent("connected", { name = "Navigator", extra = slotData({ seed_hash = "SECOND" }) })
    sim.tick(1)
    restoreRefuse()
    check(not shownKey("net.reconnected"), "no 'signal back, nothing lost' before a refusal")
    apNetResetForTesting()
end)

test("event beacons: the seed's option hides the labels it should, and leaving the seed shows them all again", function()
    sim.hiddenBeacons = {}
    apContractResetForTesting()
    applySeed({ seed_hash = "beacons", event_beacons = "important" })
    check(sim.hiddenBeacons.AP_EVT_SLUG_WHISPER, "important: the Slug's hints look like any beacon")
    check(not sim.hiddenBeacons.AP_EVT_PACKAGE, "but the package relay keeps its label")
    applySeed({ seed_hash = "beacons2", event_beacons = "hidden" })
    check(sim.hiddenBeacons.AP_EVT_PACKAGE and sim.hiddenBeacons.AP_EVT_HIJACK, "hidden: no event is labelled")
    apContractUnload()
    local function othersHidden()
        for name in pairs(sim.hiddenBeacons) do
            if name ~= "AP_EVT_SECTOR_EVENT" then return true end
        end
        return false
    end
    check(not othersHidden(), "every label is back once the seed is left")
    applySeed({ seed_hash = "beacons3" })
    check(not othersHidden(), "a seed from before the option keeps every label")
    check(sim.hiddenBeacons.AP_EVT_SECTOR_EVENT, "but without event checks the sector's guaranteed beacon is a plain one")
    applySeed({ seed_hash = "beacons4", options = { event_checks = 5 } })
    check(not sim.hiddenBeacons.AP_EVT_SECTOR_EVENT, "with event checks it is labelled")
    sim.hiddenBeacons = nil
end)

test("network: a build that names its own Archipelago game sends it before connecting", function()
    apNetResetForTesting()
    sim.net.game = nil
    _G.apGameName = "FTL Multiverse"
    apNetConnect("ws://localhost:38281", "Navigator", "")
    _G.apGameName = nil
    equals(sim.net.game, "FTL Multiverse", "the module is told the game name")
    apNetResetForTesting()
end)

test("flagship sabotage: each phase arrives weakened once, by the seed's level", function()
    applySeed({ options = { flagship_sabotage = 3 } })
    sim.startRun(true)
    local boss = sim.makeShip(1)
    boss.myBlueprint = { blueprintName = "BOSS_1" }
    boss.ship.hullIntegrity = { first = 30, second = 30 }
    local capped = {}
    boss.GetSystem = function(_, id)
        return { GetMaxPower = function() return 4 end, SetPowerCap = function(_, cap) capped[id] = cap end }
    end
    sim.enemy = boss
    sim.tick(2)
    equals(boss.ship.hullIntegrity.first, 24, "level 3: hull -20 %")
    equals(capped[0], 3, "and shields -1")
    equals(capped[3], nil, "weapons only from level 4")
    sim.tick(60)
    equals(boss.ship.hullIntegrity.first, 24, "once per phase")
    sim.enemy = nil
end)

test("flagship sabotage: off by default, and an ordinary enemy is never touched", function()
    applySeed({ options = { flagship_sabotage = 5 } })
    sim.startRun(true)
    local pirate = sim.makeShip(1)
    sim.enemy = pirate
    sim.tick(2)
    equals(pirate.ship.hullIntegrity.first, 30, "not the Flagship")
    applySeed({})
    local boss = sim.makeShip(1)
    boss.myBlueprint = { blueprintName = "BOSS_2" }
    sim.enemy = boss
    sim.tick(2)
    equals(boss.ship.hullIntegrity.first, 30, "no sabotage without the option")
    sim.enemy = nil
end)

test("flagship sabotage: Multiverse's other ships with BOSS in their name are not the Flagship", function()
    applySeed({ options = { flagship_sabotage = 5 } })
    sim.startRun(true)
    for _, name in ipairs({ "MT_BOSS_CRYSTAL_NORMAL", "MU_CRYSTAL_BOSS", "MU_HER_BOSS", "MTS_BOSS_SALT_NORMAL" }) do
        local other = sim.makeShip(1)
        other.myBlueprint = { blueprintName = name }
        sim.enemy = other
        sim.tick(2)
        equals(other.ship.hullIntegrity.first, 30, name .. " is left alone")
    end
    local boss = sim.makeShip(1)
    boss.myBlueprint = { blueprintName = "BOSS_1_NORMAL_DLC" }
    boss.ship.hullIntegrity = { first = 30, second = 30 }
    boss.GetSystem = function() return { GetMaxPower = function() return 4 end, SetPowerCap = function() end } end
    sim.enemy = boss
    sim.tick(2)
    equals(boss.ship.hullIntegrity.first, 21, "the Multiverse Flagship still is")
    sim.enemy = nil
end)

test("flagship sabotage items: each one received adds a step, the same item sent again does not", function()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ options = { flagship_sabotage = 1, flagship_sabotage_items = 2 } })
    apQueueItem({ kind = "sabotage", index = 40, display = "Flagship Sabotage" })
    apQueueItem({ kind = "sabotage", index = 41, display = "Flagship Sabotage" })
    sim.startRun(true)
    sim.tick(60)
    apQueueItem({ kind = "sabotage", index = 41, display = "Flagship Sabotage" })
    sim.tick(60)
    equals(_G.apInventory.sabotage, 2, "two items, one of them sent twice: two steps")
    local boss = sim.makeShip(1)
    boss.myBlueprint = { blueprintName = "BOSS_3" }
    boss.ship.hullIntegrity = { first = 30, second = 30 }
    local capped = {}
    boss.GetSystem = function(_, id)
        return { GetMaxPower = function() return 4 end, SetPowerCap = function(_, cap) capped[id] = cap end }
    end
    sim.enemy = boss
    sim.tick(2)
    equals(boss.ship.hullIntegrity.first, 24, "the option's step and two items: level 3, hull -20 %")
    equals(capped[0], 3, "and shields -1")
    sim.enemy = nil
    _G.apInventory.sabotage = nil
    _G.apInventory.sabotageIndices = nil
    applySeed({})
end)

test("reactor checks: each threshold the reactor reaches sends its check", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["reactor:10"] = "Reactor Power 10", ["reactor:15"] = "Reactor Power 15" } })
    sim.startRun(true)
    sim.powerManager.currentPower.second = 9
    sim.tick(61)
    check(not apCheckAlreadySent("reactor:10"), "9 power: not yet")
    sim.powerManager.currentPower.second = 12
    sim.tick(61)
    check(apCheckAlreadySent("reactor:10"), "10 reached")
    check(not apCheckAlreadySent("reactor:15"), "15 not yet")
    sim.powerManager.currentPower.second = 8
end)

test("beacon checks: beacons count across runs, every 25 sends its check", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = { ["beacons:25"] = "Explore 25 Beacons", ["beacons:50"] = "Explore 50 Beacons" } })
    sim.startRun(true)
    for _ = 1, 24 do sim.jumpArrive() end
    equals(apBeaconsExplored(), 24, "24 beacons counted")
    check(not apCheckAlreadySent("beacons:25"), "not yet")
    sim.startRun(true)
    sim.jumpArrive()
    check(apCheckAlreadySent("beacons:25"), "the 25th, in another run, sends the check")
    check(not apCheckAlreadySent("beacons:50"), "50 not yet")
    sim.jumpArrive(sim.enemy or { iShipId = 1 })
    equals(apBeaconsExplored(), 25, "the enemy's jumps do not count")
end)

test("beacon checks: a seed without them counts nothing", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({})
    sim.startRun(true)
    local before = apBeaconsExplored()
    sim.jumpArrive()
    equals(apBeaconsExplored(), before, "no beacon checks, no count")
end)

local function blueSeed()
    apContractResetForTesting()
    apForgetChecksForTesting()
    apBlueChoiceResetForTesting()
    applySeed({ loc = { ["blue:1"] = "Blue Choice 1", ["blue:2"] = "Blue Choice 2",
        ["blue:3"] = "Blue Choice 3", ["blue:4"] = "Blue Choice 4" } })
end

test("blue choice checks: Multiverse's menus opened at will (sector map, ship menu) and their submenus never count", function()
    blueSeed()
    sim.startRun(true)
    sim.jumpArrive()
    sim.showChoices("ATLAS_MENU", { 0, 2 })
    sim.pickChoice(1, "", { 0, 2 })
    sim.pickChoice(1)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:1"), "the sector map's scanner and its unnamed submenu: no check")

    sim.jumpArrive()
    sim.showChoices("STORAGE_CHECK", { 0, 2 })
    sim.pickChoice(1)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:1"), "the ship menu: no check")

    sim.showChoices("", { 0, 2 })
    sim.pickChoice(1)
    sim.tick(1)
    check(apCheckAlreadySent("blue:1"), "an unnamed event once the menu is closed counts again")
end)

test("blue choice checks: a blue choice picked sends the next check, one per beacon", function()
    blueSeed()
    sim.startRun(true)
    sim.jumpArrive()
    sim.showChoices("SOME_EVENT", { 0, 0 })
    sim.pickChoice(0)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:1"), "no blue choice on offer, nothing")

    sim.showChoices("SOME_EVENT", { 0, 2, 1 })
    sim.pickChoice(0, "SOME_EVENT_NEXT")
    sim.pickChoice(0)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:1"), "a blue choice offered but a plain one picked: nothing")

    sim.showChoices("SOME_EVENT", { 0, 2 })
    sim.pickChoice(1, "SOME_EVENT_NEXT")
    check(apCheckAlreadySent("blue:1"), "the blue one picked, read before the next box replaces it")
    equals(apBlueChoicesPicked(), 1, "counted")
    sim.pickChoice(0)

    sim.showChoices("ANOTHER_EVENT", { 2 })
    sim.pickChoice(0)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:2"), "one per beacon")

    sim.jumpArrive()
    sim.showChoices("ANOTHER_EVENT", { 0, 2 })
    sim.pickChoice(1)
    sim.tick(1)
    check(apCheckAlreadySent("blue:2"), "the next beacon, a box that just closes: read at the close")
    equals(apBlueChoicesPicked(), 2, "two in all")

    sim.jumpArrive()
    sim.showChoices("KEY_EVENT", { 0, 2 })
    sim.tick(1)
    sim.pickChoiceByKey(1, "KEY_EVENT_NEXT")
    check(apCheckAlreadySent("blue:3"), "a number key picks the blue one, nothing hovered")
    sim.pickChoice(0)

    sim.jumpArrive()
    sim.showChoices("KEY_EVENT", { 2, 0 })
    sim.keyDown(57)
    sim.tick(1)
    sim.pickChoice(1)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:4"), "a key that picked nothing is forgotten by the next frame")

    sim.showChoices("HOVER_EVENT", { 0, 2 })
    sim.choiceBox.potentialChoice = 1
    sim.tick(1)
    sim.choiceBox.potentialChoice = -1
    sim.choiceBoxShown = false
    sim.tick(1)
    check(apCheckAlreadySent("blue:4"), "hover gone once the box closed: the last one hovered")
end)

test("blue choice checks: a box made during a jump's arrival, shown some frames later, still counts", function()
    blueSeed()
    sim.startRun(true)
    sim.jumpArrive()
    -- Seen on Windows (STOREEVENT_REFUELING at the 3rd beacon): FTL makes the box, then shows it after the arrival.
    sim.showChoices("STOREEVENT_REFUELING", { 0, 0, 2, 0, 0 })
    sim.choiceBoxShown = false
    sim.tick(15)
    sim.choiceBoxShown = true
    sim.tick(30)
    sim.pickChoiceByKey(2)
    sim.tick(1)
    check(apCheckAlreadySent("blue:1"), "the blue choice picked once the box shows: counted")

    sim.jumpArrive()
    sim.showChoices("SOME_EVENT", { 0, 2 })
    sim.choiceBoxShown = false
    sim.tick(15)
    sim.choiceBoxShown = true
    sim.tick(5)
    sim.pickChoiceByKey(0)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:2"), "a plain choice picked from it still counts nothing")
end)

test("blue choice checks: an AZERTY number key picks the blue one too, at a box that just closes", function()
    blueSeed()
    sim.startRun(true)
    sim.jumpArrive()
    -- Seen on Windows: the 3rd choice of a store event, the key 3 of an AZERTY keyboard (code 34, the "), mouse away.
    sim.showChoices("STOREEVENT_REFUELING", { 0, 0, 2 })
    sim.tick(30)
    sim.pickChoiceByKey(2, nil, nil, 34)
    sim.tick(1)
    check(apCheckAlreadySent("blue:1"), "the AZERTY key 3 (a double quote) is the 3rd choice")

    sim.jumpArrive()
    sim.showChoices("SOME_EVENT", { 2, 0 })
    sim.tick(1)
    sim.pickChoiceByKey(1, nil, nil, 233)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:2"), "an AZERTY key that picks a plain choice counts nothing")

    sim.jumpArrive()
    sim.showChoices("SOME_EVENT", { 0, 2 })
    sim.tick(1)
    sim.pickChoiceByKey(1, "SOME_EVENT_NEXT", nil, 233)
    check(apCheckAlreadySent("blue:2"), "the é key is the 2nd choice, read before the next box")
    sim.pickChoice(0)
end)

test("blue choice checks: never at the beacon a run starts at", function()
    blueSeed()
    sim.startRun(true)
    sim.showChoices("START_BEACON_PRESELECT", { 0, 2 })
    sim.pickChoice(1)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:1"), "the start beacon's blue choice gives nothing")
    sim.jumpArrive()
    sim.showChoices("SOME_EVENT", { 2 })
    sim.pickChoice(0)
    sim.tick(1)
    check(apCheckAlreadySent("blue:1"), "the next beacon's does")
end)

test("blue choice checks: our own events, a seed without them and a lost run's count", function()
    blueSeed()
    sim.startRun(true)
    sim.jumpArrive()
    sim.showChoices("AP_EVT_RUNNER", { 2 })
    sim.pickChoice(0)
    sim.tick(1)
    check(not apCheckAlreadySent("blue:1"), "a blue choice of the mod's own events does not count")

    sim.startRun(true)
    sim.jumpArrive()
    sim.showChoices("SOME_EVENT", { 2 })
    sim.pickChoice(0)
    sim.tick(1)
    check(apCheckAlreadySent("blue:1"), "a new run keeps counting from the profile")

    apContractResetForTesting()
    apForgetChecksForTesting()
    apBlueChoiceResetForTesting()
    applySeed({})
    sim.startRun(true)
    sim.jumpArrive()
    local before = apBlueChoicesPicked()
    sim.showChoices("SOME_EVENT", { 2 })
    sim.pickChoice(0)
    sim.tick(1)
    equals(apBlueChoicesPicked(), before, "no blue choice checks in the seed, no count")
end)

test("sector skip: a sector the layout already crossed opens its first beacon as an exit, and the jump pays", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = 3
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sim.starMap.currentLoc = sim.makeLocation()
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, true, "sector 1: its first beacon is an exit")
    local before = sim.player.currentScrap
    sim.starMap.worldLevel = 1
    sim.starMap.currentLoc = sim.makeLocation()
    sim.jumpArrive()
    equals(sim.player.currentScrap - before, 60, "jumped on at once: the skip pays")
    equals(sim.starMap.currentLoc.beacon, true, "sector 2 was reached before too")
    sim.starMap.currentLoc = sim.makeLocation()
    sim.jumpArrive()
    sim.starMap.worldLevel = 2
    sim.starMap.currentLoc = sim.makeLocation()
    before = sim.player.currentScrap
    sim.jumpArrive()
    equals(sim.player.currentScrap, before, "sector 2 explored: nothing paid")
    check(sim.starMap.currentLoc.beacon ~= true, "sector 3 was the deepest: no exit")
    sim.starMap.worldLevel = 0
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = nil
end)

test("sector skip: off by default", function()
    apContractResetForTesting()
    applySeed({})
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = 5
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sim.starMap.currentLoc = sim.makeLocation()
    sim.jumpArrive()
    check(sim.starMap.currentLoc.beacon ~= true, "no exit without the option")
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = nil
end)

test("shop deal scrap: the seed's percent changes what a deal pays, 0 closes them", function()
    apShopGiftsConfigure(DEMO or {})
    applySeed({ options = { shop_deal_scrap = 50 } })
    sim.startRun(true)
    sim.player.currentScrap = 0
    _G.apTrapLink.enabled = false
    sim.sign("AP_DEAL_2")
    sim.tick(120)
    equals(sim.player.currentScrap, 27, "half of the 55 scrap")
    applySeed({ options = { shop_deal_scrap = 0 } })
    apApplyShopGifts()
    sim.player.currentScrap = 0
    sim.clearLog()
    sim.sign("AP_DEAL_3")
    sim.tick(120)
    equals(sim.player.currentScrap, 0, "at 0 a deal pays nothing")
    check(shownKey("deal.off"), "and says the seed has no deals")
    applySeed({})
end)

test("sector locks: the exit of sector 4 stays shut without a pass, and opens when it comes in", function()
    apContractResetForTesting()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ options = { sector_locks = 1 } })
    sim.startRun(true)
    sim.starMap.worldLevel = 3
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, false, "no pass: the exit is shut")
    apQueueItem({ kind = "pass", bp = "PLAYER_SHIP_HARD", display = "Sector Pass (The Kestrel)" })
    apInventoryMarkSynced()
    sim.tick(121)
    equals(sim.starMap.currentLoc.beacon, true, "the pass came in: open")
    sim.starMap.worldLevel = 0
    _G.apInventory.passes = nil
end)

test("hidden flagship: the exit of sector 7 stays shut for every ship until the coordinates come in", function()
    apContractResetForTesting()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ options = { hidden_flagship = 1 } })
    apInventoryMarkSynced()
    sim.startRun(true)
    sim.starMap.worldLevel = 3
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, true, "sector 4 is not touched")
    sim.starMap.worldLevel = 6
    sim.clearLog()
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, false, "sector 7 without the coordinates: shut")
    check(shownKey("flagship.hidden"), "and the player is told why")
    apQueueItem({ kind = "flagship", display = "Flagship Coordinates" })
    sim.tick(121)
    equals(sim.starMap.currentLoc.beacon, true, "the coordinates came in: open")
    check(shownKey("flagship.found"), "and the player is told")
    applySeed({ options = { hidden_flagship = 0 } })
    _G.apInventory.flagship = nil
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, true, "option off: sector 7 opens as before")
    sim.starMap.worldLevel = 0
    applySeed({})
end)

test("sector locks: a run continued on the exit beacon stays shut, even when FTL rebuilds the map", function()
    apContractResetForTesting()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ options = { sector_locks = 1 } })
    sim.startRun(true)
    sim.menuOpen = false
    sim.starMap.worldLevel = 3
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.loc = { x = 120, y = 80 }
    sim.starMap.currentLoc.beacon = true
    sim.tick(61)
    equals(sim.starMap.currentLoc.beacon, false, "continued on the exit, no jump: shut all the same")
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.loc = { x = 120, y = 80 }
    sim.starMap.currentLoc.beacon = true
    sim.tick(61)
    equals(sim.starMap.currentLoc.beacon, false, "the map built again from the save: still shut")
    -- The pass comes in while the server is still sending the items again: nothing confirms it yet.
    apInventoryUnsyncForTesting()
    apQueueItem({ kind = "pass", bp = "PLAYER_SHIP_HARD", display = "Sector Pass (The Kestrel)" })
    sim.tick(61)
    -- FTL restarted and the run continued offline: the pass is in the inventory, but nothing confirms it yet.
    apContractResetForTesting()
    apInventoryUnsyncForTesting()
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.loc = { x = 120, y = 80 }
    sim.starMap.currentLoc.beacon = true
    sim.tick(121)
    equals(sim.starMap.currentLoc.beacon, false, "offline: shut until the server confirms the pass")
    applySeed({ options = { sector_locks = 1 } })
    sim.tick(121)
    equals(sim.starMap.currentLoc.beacon, false, "connected, items not all back yet: still shut")
    apInventoryMarkSynced()
    sim.tick(121)
    equals(sim.starMap.currentLoc.beacon, true, "the pass confirmed: the exit saved shut opens again")
    sim.starMap.worldLevel = 0
    sim.menuOpen = nil
    _G.apInventory.passes = nil
end)

test("sector locks: a warp to a secret sector with the same number does not open its exit", function()
    apContractResetForTesting()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ options = { sector_locks = 1 } })
    apInventoryMarkSynced()
    sim.startRun(true)
    sim.menuOpen = false
    sim.starMap.worldLevel = 3
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.loc = { x = 120, y = 80 }
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, false, "the exit of sector 4 is shut")
    -- The Crystal sector: same worldLevel, a new map, its exit elsewhere.
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.loc = { x = 400, y = 200 }
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, false, "the exit of the secret sector is shut too")
    sim.starMap.currentLoc.beacon = true
    sim.tick(61)
    equals(sim.starMap.currentLoc.beacon, false, "and stays shut when FTL builds it again")
    apQueueItem({ kind = "pass", bp = "PLAYER_SHIP_HARD", display = "Sector Pass (The Kestrel)" })
    sim.tick(121)
    equals(sim.starMap.currentLoc.beacon, true, "the pass came in: open")
    sim.starMap.worldLevel = 0
    sim.menuOpen = nil
    _G.apInventory.passes = nil
end)

test("sector locks: offline, a seed's run keeps its locks with its last passes, a vanilla run is left alone", function()
    apContractResetForTesting()
    _G.apInventory = { ships = {}, systemCaps = {}, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ seed_name = "OFFLINELOCKS", options = { sector_locks = 1 } })
    apInventoryMarkSynced()
    sim.startRun(true)
    sim.menuOpen = false
    sim.tick(61)
    equals(sim.runVariables["ap_locks_known"], 1, "the option is written in the run's save")
    -- FTL restarted, the run continued offline: the options never come in, the inventory is empty.
    apContractResetForTesting()
    apInventoryUnsyncForTesting()
    sim.clearLog()
    sim.starMap.worldLevel = 3
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, false, "offline arrival on the exit of sector 4: shut")
    check(shownKey("sector_locks.offline"), "and the player is told to connect again")
    -- A pass the run had before going offline still counts.
    sim.runVariables["ap_pass_known"] = 1
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, true, "the pass it had: the exit opens offline")
    -- A run that never saw a seed: nothing shut.
    sim.startRun(true)
    sim.menuOpen = false
    sim.starMap.currentLoc = sim.makeLocation()
    sim.starMap.currentLoc.beacon = true
    sim.jumpArrive()
    equals(sim.starMap.currentLoc.beacon, true, "a vanilla run offline: the exit stays open")
    sim.starMap.worldLevel = 0
    sim.menuOpen = nil
    applySeed({})
end)

test("offline, a seed's run holds its checks and sends them once connected again to that seed", function()
    apContractResetForTesting()
    applySeed({ seed_name = "OFFLINEHELD", loc = { ["sys:shields"] = "Shields" } })
    apInventoryMarkSynced()
    sim.startRun(true)
    sim.menuOpen = false
    sim.tick(61)
    apContractResetForTesting()
    apInventoryUnsyncForTesting()
    sim.clearLog()
    local before = apHeldCheckCount()
    apSendCheck("sys:shields", "Shields")
    equals(apHeldCheckCount(), before + 1, "offline: the check is held, not thrown away")
    check(shownKey("check.offline_held"), "and the player knows it waits for the connection")
    applySeed({ seed_name = "OFFLINEHELD", loc = { ["sys:shields"] = "Shields" } })
    apInventoryMarkSynced()
    sim.tick(61)
    equals(apHeldCheckCount(), before, "connected again: the held check went out")
    sim.menuOpen = nil
    applySeed({})
end)

test("toasts: checks made while the server is away are not announced as sent", function()
    local loc = { ["sys:shields"] = "Shields", ["sys:engines"] = "Engines", ["sys:oxygen"] = "Oxygen",
                  ["sys:medbay"] = "Medbay" }
    applySeed({ seed_name = "HELDTOAST", loc = loc })
    apInventoryMarkSynced()
    sim.startRun(true)
    sim.menuOpen = false
    apNotifyResetForTesting()
    _G.apNetState.connected = false
    for id, label in pairs(loc) do apSendCheck(id, label) end
    apNotifyFlushForTesting()
    check(shownKey("check.held.many", { n = 4 }), "the burst says the checks wait for the server")
    check(not shownKey("check.sent.many", { n = 4 }), "and not that they were sent")
    sim.menuOpen = nil
    applySeed({})
end)

test("sector skip: the first beacon of a new run is judged too, without a jump", function()
    apContractResetForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = 3
    sim.startRun(true)
    sim.starMap.worldLevel = 0
    sim.starMap.currentLoc = sim.makeLocation()
    apSectorSkipArrive()
    equals(sim.starMap.currentLoc.beacon, true, "sector 1's start beacon is an exit")
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = nil
end)

test("shop deal scrap: at 0 a closed deal costs nothing, and opens again at its price", function()
    applySeed({ options = { shop_deal_scrap = 0 } })
    apApplyShopGifts()
    local desc = Hyperspace.Blueprints:GetAugmentBlueprint("AP_DEAL_2").desc
    equals(desc.cost, 0, "closed: free, a click takes nothing")
    apShopGiftsForgetSeed()
    applySeed({})
    apApplyShopGifts()
    equals(Hyperspace.Blueprints:GetAugmentBlueprint("AP_DEAL_2").desc.cost, 10, "open again: its price back")
end)

test("sector skip: the start beacon stays an exit while the offer stands, even if the game rebuilds it", function()
    apContractResetForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = 3
    sim.startRun(true)
    sim.menuOpen = false
    sim.starMap.worldLevel = 0
    sim.starMap.currentLoc = sim.makeLocation()
    sim.tick(31)
    check(sim.starMap.currentLoc.beacon == true, "offered: an exit")
    sim.starMap.currentLoc = sim.makeLocation()
    sim.tick(31)
    check(sim.starMap.currentLoc.beacon == true, "the rebuilt start beacon is an exit again")
    sim.menuOpen = nil
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = nil
end)

test("fight traps: one armed when the run ends waits for the first fight of the next run", function()
    sim.meta["ap_trap_asb"] = nil
    sim.startRun(true)
    apQueueItem({ kind = "trap", eff = "asb" })
    sim.tick(60)
    equals(apTrapAsbArmed(), 1, "armed")
    sim.startRun(true)
    equals(apTrapAsbArmed(), 1, "still armed in the new run")
    sim.meta["ap_trap_asb"] = nil
end)

test("sector skip: refused, the offer is gone for the sector and no other beacon turns into an exit", function()
    apContractResetForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = 3
    sim.startRun(true)
    sim.menuOpen = false
    sim.starMap.worldLevel = 0
    local start = sim.makeLocation()
    start.loc = { x = 100, y = 200 }
    local second = sim.makeLocation()
    second.loc = { x = 300, y = 150 }
    local list = { [0] = start, [1] = second }
    sim.starMap.locations = { size = function() return 2 end }
    setmetatable(sim.starMap.locations, { __index = function(_, i) return list[i] end })
    sim.starMap.currentLoc = start
    sim.tick(62)
    check(start.beacon == true, "offered: the start beacon is an exit")
    -- FTL points currentLoc at the destination while the ship jumps.
    sim.starMap.currentLoc = second
    sim.tick(31)
    check(second.beacon ~= true, "the beacon jumped to never becomes an exit")
    sim.jumpArrive()
    check(start.beacon == false, "refused: the start beacon is no exit any more")
    sim.starMap.currentLoc = start
    sim.tick(31)
    check(start.beacon == false, "and stays so for the rest of the sector")
    sim.starMap.locations = nil
    sim.menuOpen = nil
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = nil
end)

test("sector skip: the start beacon is taken once the new sector's map is laid out, not at the arrival", function()
    apContractResetForTesting()
    applySeed({ options = { sector_skip = 1 } })
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = 4
    sim.startRun(true)
    sim.menuOpen = false
    sim.starMap.worldLevel = 1
    local old = sim.makeLocation()
    old.loc = { x = 900, y = 300 }
    sim.starMap.currentLoc = old
    sim.jumpArrive()
    -- FTL then lays out sector 2 and puts the ship on its start beacon.
    local start = sim.makeLocation()
    start.loc = { x = 80, y = 250 }
    sim.starMap.currentLoc = start
    sim.tick(31)
    check(start.beacon == true, "the new sector's start beacon is the exit")
    sim.menuOpen = nil
    sim.starMap.worldLevel = 0
    sim.meta["ap_reached_PLAYER_SHIP_HARD"] = nil
end)

test("free upgrades: a system put aboard by Archipelago at level 2 does not count that level as a head start", function()
    withTeleporterPlace()
    sim.buildAddedSystems, sim.addedSystemLevels = true, { teleporter = 2 }
    applySeed({ kinds = { "cap" }, options = { system_install = 1, free_upgrades = 1 } })
    apQueueItem({ kind = "cap", sys = "teleporter", n = 0, display = "Teleporter blueprint" })
    apQueueItem({ kind = "cap", sys = "teleporter", n = 1, display = "Progressive Teleporter" })
    drain()
    sim.startRun(true)
    apApplySystemRules()
    local teleporter
    local list = sim.player.vSystemList
    for i = 0, list:size() - 1 do
        if list[i].name == "teleporter" then teleporter = list[i] end
    end
    check(teleporter ~= nil, "the teleporter is aboard")
    equals(teleporter.powerState.second, 2, "built at 2, the level Archipelago allows: nothing more for free")
    equals(teleporter.maxLevel, 2, "and nothing more to buy")
    sim.buildAddedSystems, sim.addedSystemLevels, sim.hullPlaces = nil, nil, nil
end)

test("system caps: a system bought after the first jump does not count its first levels as a head start", function()
    _G.apInventory = { ships = {}, systemCaps = { drones = 2 }, startingUpgrades = {}, shopAvailability = {} }
    applySeed({ kinds = { "cap" } })
    sim.startRun(true)
    apApplySystemRules()
    sim.jumpArrive()
    local drones = { name = "drones", iSystemType = "drones", powerState = { first = 2, second = 2 }, maxLevel = 8,
                     healthState = { first = 2, second = 2 }, UpgradeSystem = function() return false end }
    sim.player.vSystemList:push_back(drones)
    apApplySystemRules()
    equals(drones.maxLevel, 2, "bought at 2 with 2 allowed: no third level to buy")
end)

test("a seed made with another apworld version says so once, an older seed without a version says nothing", function()
    apContractResetForTesting()
    sim.clearLog()
    applySeed({ seed_name = "VERSIONS1", world_version = "0.5.0" })
    check(shownKey("contract.version_mismatch", { seed = "0.5.0", mod = apModVersion }), "the player is told")
    sim.clearLog()
    applySeed({ seed_name = "VERSIONS1", world_version = "0.5.0" })
    check(not shownKey("contract.version_mismatch", { seed = "0.5.0", mod = apModVersion }), "only once per seed")
    sim.clearLog()
    applySeed({ seed_name = "VERSIONS2", world_version = apModVersion })
    applySeed({ seed_name = "VERSIONS3" })
    applySeed({ seed_name = "VERSIONS4", world_version = apModVersion .. "-mv.1" })
    check(not shownKey("contract.version_mismatch", { seed = apModVersion, mod = apModVersion }),
        "same version, no version or only a suffix: nothing")
    check(not warnVersion(nil) and not warnVersion(apModVersion .. "-mv.2"), "nothing to say for those")
    applySeed({})
end)

test("a seed from another apworld version stays written on the home card and in the TAB, not only in a message", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    applySeed({ seed_name = "VERSIONS5", world_version = "0.6.9", goal = { kind = "victories", count = 3 } })
    local line = apT("contract.version_mismatch", { seed = "0.6.9", mod = apModVersion:match("^(%d+%.%d+%.%d+)") })
    equals(apVersionMismatchText(), line, "the line is kept")
    sim.renderMenu()
    check(sim.drawnParagraph(line), "the connected home card says it")
    for _ = 1, 3000 do sim.renderMenu() end
    check(sim.drawnParagraph(line), "and still says it a minute later")
    sim.startRun(true)
    if not apDashboardOpen() then apToggleHud() end
    apDashboardPage("overview")
    sim.renderGui()
    check(sim.drawnText(apT("dash.goal.version", apVersionMismatch())), "the TAB's goal card says it too")
    apToggleHud()
    applySeed({ seed_name = "VERSIONS6", world_version = apModVersion })
    equals(apVersionMismatchText(), nil, "a seed of the same version: no line")
    applySeed({})
end)

test("toasts: a message with no room under the home card waits instead of running out unseen", function()
    apNotifyResetForTesting()
    apNotifyPlaceMenu()
    local saved = _G.apHomeStackBottom
    _G.apHomeStackBottom = 540
    apNotifyWarning("a warning nobody could see")
    for _ = 1, 3000 do apDrawToasts() end
    equals(#apToastsForTesting(), 1, "still waiting after a minute with no room")
    _G.apHomeStackBottom = 200
    for _ = 1, 3000 do apDrawToasts() end
    equals(#apToastsForTesting(), 0, "shown once there is room, then gone")
    _G.apHomeStackBottom = saved
    apNotifyPlaceRun()
end)

test("an AP STORE package's bubble has no weapon stats, a real weapon keeps them", function()
    local package = { name = "AP_GIFT_2", desc = { description = { data = "Next packages: sector 3", isLiteral = true } } }
    local laser = { name = "LASER_BURST_2", desc = { description = { data = "A laser", isLiteral = false } } }
    local function run(event, bp, text)
        local out = text
        for _, fn in ipairs(sim.handlers[event] or {}) do
            local _, value = fn(bp, out)
            if value ~= nil then out = value end
        end
        return out
    end
    equals(run("WEAPON_STATBOX", package, "Damage: 0\nCooldown: 99"), "", "no stats under a package")
    equals(run("WEAPON_DESCBOX", package, "Next packages: sector 3\nDamage: 0"), "Next packages: sector 3",
        "its bubble only says what it is")
    equals(run("WEAPON_STATBOX", laser, "Damage: 1"), "Damage: 1", "a real weapon keeps its stats")
end)
