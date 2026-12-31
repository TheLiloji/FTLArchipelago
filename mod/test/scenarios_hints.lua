local function seedWithTwoLocations()
    apContractResetForTesting()
    apForgetChecksForTesting()
    apNetResetForTesting()
    apHintsForgetSeed()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({
        seed_hash = "HINTS",
        loc = {
            ["PLAYER_SHIP_HARD:sector:3"] = "Kestrel Cruiser A: Reach sector 3",
            ["PLAYER_SHIP_HARD:sector:4"] = "Kestrel Cruiser A: Reach sector 4",
        },
    }) })
    sim.net.connected = true
    sim.tick(1)
end

local function hintRequests()
    local names = {}
    for _, call in ipairs(sim.net.calls) do
        if call[1] == "HintLocation" then names[#names + 1] = call.name end
    end
    return names
end

test("hints: the slug asks the server for a real hint, on a location not yet visited", function()
    seedWithTwoLocations()
    apCheckAlreadySent("x")
    apSendCheck("PLAYER_SHIP_HARD:sector:3", "Sector 3")
    sim.startRun(true)
    sim.player.currentScrap = 50
    sim.openChoiceBox("AP_EVT_SLUG_WHISPER")
    sim.player.currentScrap = 30
    sim.clearLog()

    playBranch("AP_EVT_SLUG_WHISPER_A")

    local names = hintRequests()
    equals(#names, 1, "only one request goes out")
    equals(names[1], "Kestrel Cruiser A: Reach sector 4", "for the only location left to visit")
    equals(sim.player.currentScrap, 30, "the service is rendered, the 20 stay paid")
    check(shownKey("event.hint.asked"), "the player knows the answer is coming")
end)

test("hints: with no server the slug returns the scrap instead of selling hot air", function()
    apContractResetForTesting()
    apNetResetForTesting()
    apHintsForgetSeed()
    sim.startRun(true)
    sim.player.currentScrap = 50
    sim.openChoiceBox("AP_EVT_SLUG_WHISPER")
    sim.player.currentScrap = 30
    sim.clearLog()

    playBranch("AP_EVT_SLUG_WHISPER_A")

    equals(#hintRequests(), 0, "nothing goes out")
    equals(sim.player.currentScrap, 50, "the 20 are returned")
    check(shownKey("event.hint.nothing", { scrap = 20 }), "and the player knows why")
end)

test("hints: the server's updated list marks a hint found elsewhere, and the dashboard drops it", function()
    seedWithTwoLocations()
    sim.netEvent("hint", { name = "Ion Blast II", sender = "Navigator", other = "Nina",
                           extra = "Nina's Garden", value = 0, index = 0 })
    sim.tick(1)
    local open = false
    for _, hint in ipairs(apHintsForDisplay(50)) do
        if hint.item == "Ion Blast II" then open = true end
    end
    check(open, "the hint is open")
    -- Nina finds it, or collects: the module passes on the list the server sends again.
    sim.netEvent("hint", { name = "Ion Blast II", sender = "Navigator", other = "Nina",
                           extra = "Nina's Garden", value = 1, index = 0 })
    sim.tick(1)
    for _, hint in ipairs(apHintsForDisplay(50)) do
        check(hint.item ~= "Ion Blast II", "found, it leaves the list")
    end
end)

test("hints: a hint arriving from the server shows once and stays on the dashboard", function()
    seedWithTwoLocations()
    sim.clearLog()
    sim.netEvent("hint", { name = "Burst Laser II", sender = "Navigator", other = "Nina",
                           extra = "Nina's Temple", value = 0, index = 0 })
    sim.tick(1)
    local text = apT("hint.received.mine", { item = "Burst Laser II", finder = "Nina",
                                              location = "Nina's Temple" })
    check(sim.shown(text), "the player sees where their item is waiting")

    sim.clearLog()
    sim.netEvent("hint", { name = "Burst Laser II", sender = "Navigator", other = "Nina",
                           extra = "Nina's Temple", value = 0, index = 0 })
    sim.tick(1)
    check(not sim.shown(text), "the same hint does not repeat")

    sim.startRun(true)
    apToggleHud()
    sim.renderGui()
    apToggleHud()
    check(sim.drawnText(apT("hud.hints")), "the dashboard has its section")
    check(sim.drawnText("Burst Laser II"), "and the hint is in it")
end)

test("hints: our shop packages hinted together make one line, other hints keep theirs", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    apNetResetForTesting()
    apHintsForgetSeed()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({
        seed_hash = "SHOPHINTS",
        loc = { ["shop:1"] = "Archipelago Shop 01", ["shop:2"] = "Archipelago Shop 02",
                ["shop:3"] = "Archipelago Shop 03" },
    }) })
    sim.net.connected = true
    sim.tick(1)
    apNotifyResetForTesting()
    sim.clearLog()
    for slot = 1, 3 do
        sim.netEvent("hint", { name = "Item " .. slot, sender = "Axel", other = "Navigator",
                               extra = "Archipelago Shop 0" .. slot, value = 0, index = 0 })
    end
    sim.netEvent("hint", { name = "Burst Laser II", sender = "Navigator", other = "Nina",
                           extra = "Nina's Temple", value = 0, index = 0 })
    sim.tick(2)
    check(sim.shown(apT("hint.shop.many", { n = 3 })), "the three packages: one line")
    check(not sim.shown("Item 2"), "not one line each")
    check(sim.shown(apT("hint.received.mine", { item = "Burst Laser II", finder = "Nina", location = "Nina's Temple" })),
        "a hint from another world still shows on its own")
    equals(#apHintsForDisplay(10), 4, "all are kept in the hints of the TAB")
    sim.clearLog()
    sim.netEvent("hint", { name = "Item 4", sender = "Axel", other = "Navigator",
                           extra = "Archipelago Shop 01", value = 0, index = 0 })
    sim.tick(2)
    check(sim.shown("Item 4"), "a single package hinted alone keeps its full line")
end)

test("hints: ones already known at connection make no noise", function()
    seedWithTwoLocations()
    sim.clearLog()
    sim.netEvent("hint", { name = "Rock Cruiser Key", sender = "Navigator", other = "Axel",
                           extra = "Axel's Cave", value = 0, index = 1 })
    sim.tick(1)
    check(not sim.shown("Rock Cruiser Key"), "no notification for an already known hint")
    equals(#apHintsForDisplay(5), 1, "but it is kept")
end)

test("hints: an already found hint does not stay displayed", function()
    seedWithTwoLocations()
    sim.netEvent("hint", { name = "Scrap", sender = "Navigator", other = "Axel",
                           extra = "Axel's Cave", value = 1, index = 1 })
    sim.tick(1)
    equals(#apHintsForDisplay(5), 0, "the item already arrived: nothing to look for")
end)

test("hints: a hint at one of our locations leaves the list once we do that check", function()
    seedWithTwoLocations()
    sim.netEvent("hint", { name = "Burst Laser II", sender = "Axel", other = "Navigator",
                           extra = "Kestrel Cruiser A: Reach sector 3", value = 0, index = 0 })
    sim.tick(1)
    equals(#apHintsForDisplay(5), 1, "still to find")
    apSendCheck("PLAYER_SHIP_HARD:sector:3", "Sector 3")
    equals(#apHintsForDisplay(5), 0, "found here, before the server says so on the next connection")
end)

test("hints: the answer to a hint scout does not fall into the shop", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    apNetResetForTesting()
    apNetConnect("ws://localhost:38281", "Navigator", "")
    sim.netEvent("connected", { name = "Navigator", extra = slotData({
        seed_hash = "HINTS",
        loc = {
            ["shop:1"] = "Archipelago Shop 1",
            ["PLAYER_SHIP_HARD:sector:4"] = "Kestrel Cruiser A: Reach sector 4",
        },
        shop = { mode = "rarity_boost", deliver = false, baseline = {}, slots = 1 },
    }) })
    sim.net.connected = true
    sim.tick(1)

    sim.netEvent("scout", { name = "Archipelago Shop 1", sender = "Axel",
                            extra = "20 Scrap", value = 0 })
    sim.netEvent("scout", { name = "Kestrel Cruiser A: Reach sector 4", sender = "Nina",
                            extra = "Burst Laser II", value = 1 })
    sim.tick(1)

    local locations = {}
    for _, package in ipairs(_G.apShopGifts or {}) do locations[#locations + 1] = tostring(package.location) end
    equals(#locations, 1, "a single package: " .. table.concat(locations, ", "))
    equals(locations[1], "shop:1", "the shop's one, not the location we wanted a hint for")
end)

test("hints: the runner caught gives a free hint, and its logs bought over comms cost 25", function()
    seedWithTwoLocations()
    sim.startRun(true)
    sim.player.currentScrap = 50
    sim.clearLog()
    playBranch("AP_RUNNER_CAUGHT")
    equals(#hintRequests(), 1, "catching the runner asks the server for a hint")
    equals(sim.player.currentScrap, 50, "for free")
    check(shownKey("event.runner.hint"), "the player knows the answer is coming")
end)

test("hints: the runner's logs are refunded when no hint can be given", function()
    apContractResetForTesting()
    apNetResetForTesting()
    apHintsForgetSeed()
    sim.startRun(true)
    sim.player.currentScrap = 50
    sim.openChoiceBox("AP_EVT_RUNNER")
    sim.player.currentScrap = 25
    sim.clearLog()
    playBranch("AP_EVT_RUNNER_B")
    equals(#hintRequests(), 0, "nothing goes out")
    equals(sim.player.currentScrap, 50, "the 25 are returned")
    check(shownKey("event.runner.bought_nothing", { scrap = 25 }), "and the player knows why")
end)
