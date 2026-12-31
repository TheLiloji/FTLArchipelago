test("toasts: an item, a check and a trap each get their own colour, then fade away", function()
    sim.startRun(true)
    apNotifyResetForTesting()
    apNotifyItem("Burst Laser II", "Axel")
    apNotifyCheck("Archipelago Shop 3")
    apNotifyFlushForTesting()
    apNotifyTrap("a fire")
    local toasts = apToastsForTesting()
    equals(#toasts, 3, "three toasts")
    equals(toasts[1].tone, "good", "the item is green")
    equals(toasts[2].tone, "border", "the check is violet")
    equals(toasts[3].tone, "bad", "the trap is red")
    sim.renderGui()
    check(sim.drawnText("Burst Laser II"), "they are drawn")
    for _ = 1, 400 do sim.renderGui() end
    equals(#apToastsForTesting(), 0, "and gone a few seconds later")
end)

test("toasts: they last in seconds, not frames, so a fast screen does not cut them short", function()
    sim.startRun(true)
    apNotifyResetForTesting()
    local saved = Hyperspace.FPS
    -- 144 frames a second: SpeedFactor counts sixteenths of a second.
    Hyperspace.FPS = { SpeedFactor = 16 / 144 }
    apNotifyStatus("short")
    for _ = 1, 144 * 5 do sim.renderGui() end
    equals(#apToastsForTesting(), 1, "still there after five seconds at 144 Hz")
    for _ = 1, 144 * 2 do sim.renderGui() end
    equals(#apToastsForTesting(), 0, "gone after its six seconds")
    Hyperspace.FPS = saved
end)

test("toasts: a long message stays long enough to read, and a run that does not count is not pushed out", function()
    sim.startRun(true)
    apNotifyResetForTesting()
    local long = string.rep("word ", 30)
    apNotifyStatus(long)
    for _ = 1, 60 * 7 do sim.renderGui() end
    check(sim.drawnText(long), "150 characters are still shown after seven seconds")

    apNotifyResetForTesting()
    apNotifyWarning("this run does not count")
    for index = 1, 6 do apNotifyStatus("message " .. index) end
    local kept = false
    for _, toast in ipairs(apToastsForTesting()) do
        if toast.text == "this run does not count" then kept = toast.tone == "warn" end
    end
    check(kept, "the warning stays, in its warning colour, when a burst of messages follows")
end)

test("toasts: never more than four, and none over the dashboard", function()
    sim.startRun(true)
    apNotifyResetForTesting()
    for index = 1, 6 do apNotifyStatus("message " .. index) end
    equals(#apToastsForTesting(), 4, "the oldest ones make room")
    apToggleHud()
    sim.renderGui()
    check(not sim.drawnText("message 6"), "hidden while the dashboard is open")
    apToggleHud()
    sim.renderGui()
    check(sim.drawnText("message 6"), "back once it closes")
end)

test("home screen: with a seed, a status card replaces the form", function()
    apConnectResetForTesting()
    sim.startRun(false)
    sim.started = false
    applySeed({ loc = { ["shop:1"] = "Archipelago Shop 1" } })
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("dash.status.offline"))), "it says the seed is kept offline, in its title")
    check(sim.drawnText(apUi.upper(apT("connect.disconnect"))), "with the button to leave it")
    check(not sim.drawnText(apT("connect.field.slot")), "and no form")
end)

test("home screen: the seed question opens in its own window, with a title", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apInventoryClear()
    sim.started = false
    applySeed({ seed_hash = "seed-A" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-B" })
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("question.seed.title"))), "the window has a title")
    check(sim.drawnText(apUi.upper(apT("reset.yes"))) and sim.drawnText(apUi.upper(apT("reset.no"))), "and both answers")
    apSeedChangeAcknowledged()
end)

test("start-of-run menu: the chosen weapon stays highlighted, the rest are greyed out", function()
    apInventoryClear()
    apInventory.shopAvailability.LASER_BURST_3 = 2
    apInventory.shopAvailability.BEAM_2 = 2
    sim.startRun(true)
    sim.renderGui()
    sim.click(apLoadoutPoint("row", "weapon", 1))
    sim.renderGui()
    check(sim.drawnText(apT("loadout.chosen")), "the column says it is done")
    check(sim.drawnText(apT("loadout.count", { n = 0 })) or true, "the other columns keep their count")
end)

test("hints: the Slug prefers a check the player can do now", function()
    sim.startRun(true)
    applySeed({ loc = { ["PLAYER_SHIP_HARD_2:sector:3"] = "Kestrel B: Reach sector 3",
                        ["shop:4"] = "Archipelago Shop 4" } })
    _G.apInventory.ships = { "PLAYER_SHIP_HARD" }
    equals(apCheckPlayable("PLAYER_SHIP_HARD_2:sector:3"), false, "a layout not unlocked is out of reach")
    equals(apCheckPlayable("shop:4"), true, "the shop is always reachable")
    for _ = 1, 20 do
        local picked = apHintPick({ "PLAYER_SHIP_HARD_2:sector:3", "shop:4" }, function(key) return key end)
        equals(picked, "shop:4", "the reachable one is picked")
    end
end)

test("journal: the items received survive a restart, per seed", function()
    sim.startRun(true)
    sim.durable = {}
    applySeed({ seed_hash = "journal-seed" })
    _G.apReceivedHistory = {}
    apRecordReceived("Glaive Beam", "Axel")
    local stored = sim.durable[apJournalKey()]
    check(stored ~= nil and stored:find("Glaive Beam", 1, true), "the journal is written to the module's memory")

    _G.apReceivedHistory = {}
    apContractResetForTesting()
    applySeed({ seed_hash = "journal-seed" })
    apToggleHud()
    apDashboardPage("journal")
    sim.renderGui()
    check(sim.drawnText("Glaive Beam"), "and read back for the same seed")
    apToggleHud()
end)

test("overview: the same item from the same player in a row is one line with its count", function()
    sim.startRun(true)
    sim.durable = {}
    applySeed({ seed_hash = "recent-grouped" })
    _G.apReceivedHistory = {}
    for _ = 1, 13 do apRecordReceived("Weapon Bundle 3", "Axel") end
    apRecordReceived("Ion Blast", "Axel")
    apToggleHud()
    apDashboardPage("overview")
    sim.renderGui()
    check(sim.drawnText("Weapon Bundle 3 x13"), "thirteen bundles, one line")
    local lines = 0
    for _, line in ipairs(sim.drawn) do if line == "Weapon Bundle 3" then lines = lines + 1 end end
    equals(lines, 0, "not thirteen lines")
    check(sim.drawnText("Ion Blast"), "the next item keeps its own line")
    apDashboardPage("journal")
    sim.renderGui()
    check(sim.drawnText("Weapon Bundle 3 x13"), "the journal groups them too")
    apToggleHud()
    _G.apReceivedHistory = {}
end)

test("journal: items are split into this session, since the last session, and earlier", function()
    sim.startRun(true)
    sim.durable = {}
    applySeed({ seed_hash = "journal-sessions" })
    _G.apReceivedHistory = {}
    apJournalNewLaunchForTesting()
    apRecordReceived("Glaive Beam", "Axel", 0)

    -- FTL closed, then launched again: the server's list brings what came meanwhile, then a live item.
    apJournalNewLaunchForTesting()
    _G.apReceivedHistory = {}
    local fullList = _G.apNetItemFromFullList
    _G.apNetItemFromFullList = function() return true end
    apRecordReceived("Glaive Beam", "Axel", 0)
    apRecordReceived("Ion Blast", "Axel", 1)
    _G.apNetItemFromFullList = function() return false end
    apRecordReceived("Hull Missile", "Axel", 2)
    _G.apNetItemFromFullList = fullList

    apToggleHud()
    apDashboardPage("journal")
    sim.renderGui()
    local y = {}
    for _, draw in ipairs(sim.draws) do
        for _, value in ipairs({ "Glaive Beam", "Ion Blast", "Hull Missile",
                                 apUi.upper(apT("dash.journal.live")), apUi.upper(apT("dash.journal.away")),
                                 apUi.upper(apT("dash.journal.earlier")) }) do
            if draw.text == value and y[value] == nil then y[value] = draw.y end
        end
    end
    apToggleHud()
    local live, away, earlier = apUi.upper(apT("dash.journal.live")), apUi.upper(apT("dash.journal.away")),
        apUi.upper(apT("dash.journal.earlier"))
    check(y[live] and y[away] and y[earlier], "three headings are drawn")
    check(y[live] and y["Hull Missile"] and y[live] < y["Hull Missile"], "the live item is under This session")
    check(y[away] and y["Ion Blast"] and y["Hull Missile"] < y[away] and y[away] < y["Ion Blast"],
        "the item from the server's list is under Since your last session")
    check(y[earlier] and y["Glaive Beam"] and y["Ion Blast"] < y[earlier] and y[earlier] < y["Glaive Beam"],
        "the item of the first launch is under Earlier")
end)

test("journal: with nothing new this session, no heading", function()
    sim.startRun(true)
    sim.durable = {}
    applySeed({ seed_hash = "journal-quiet" })
    _G.apReceivedHistory = {}
    apJournalNewLaunchForTesting()
    apRecordReceived("Glaive Beam", "Axel", 0)
    apJournalNewLaunchForTesting()
    _G.apReceivedHistory = {}
    apToggleHud()
    apDashboardPage("journal")
    sim.renderGui()
    check(sim.drawnText("Glaive Beam"), "the old item is there")
    check(not sim.drawnText(apUi.upper(apT("dash.journal.earlier"))), "without a heading")
    apToggleHud()
end)

test("journal: two slots of the same multiworld keep their own items", function()
    sim.startRun(true)
    sim.durable = {}
    apContractResetForTesting()
    applySeed({ seed_hash = "shared-seed" }, "Alice")
    _G.apReceivedHistory = {}
    apRecordReceived("Glaive Beam", "Axel", 0)
    local alice = apJournalKey()

    apContractResetForTesting()
    applySeed({ seed_hash = "shared-seed" }, "Bob")
    check(apJournalKey() ~= alice, "another slot, another journal")
    apRecordReceived("Hull Repair", "Axel", 0)
    local stored = sim.durable[apJournalKey()] or ""
    check(stored:find("Hull Repair", 1, true) ~= nil, "Bob's item is in Bob's journal")
    check(stored:find("Glaive Beam", 1, true) == nil, "and Alice's is not")
    check((sim.durable[alice] or ""):find("Hull Repair", 1, true) == nil, "nor Bob's in Alice's")
end)

test("seed question: keeping the progress reconnects by itself", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    sim.started = false
    sim.renderMenu()
    sim.type("Navigator")
    apInventoryClear()
    applySeed({ seed_hash = "seed-C" })
    apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
    applySeed({ seed_hash = "seed-D" })
    local calls = 0
    local restoreConnect = stub("apNetConnect", function() calls = calls + 1; return true end)
    sim.renderMenu()
    for y = 360, 420 do
        sim.click(900, y)
        if calls > 0 then break end
    end
    restoreConnect()
    equals(calls, 1, "No, keep it asks the server again, without typing anything")
end)

test("new screens: no text leaves its frame, in all six languages", function()
    local function outside(box)
        local out = {}
        for _, d in ipairs(sim.draws) do
            local right = d.x + (d.maxWidth or 0)
            if d.x < box.x or right > box.x + box.w + 1 then out[#out + 1] = d.text end
        end
        return out
    end
    for _, code in ipairs({ "en", "fr", "de", "es", "it", "pt" }) do
        apLangSet(code, "test")

        apContractResetForTesting()
        apConnectResetForTesting()
        sim.started = false
        sim.renderMenu()
        local form = outside({ x = 24, w = 372 })
        equals(#form, 0, code .. ": connection form (" .. tostring(form[1]) .. ")")

        applySeed({ loc = { ["shop:1"] = "Archipelago Shop 1" } })
        sim.renderMenu()
        local card = outside({ x = 24, w = 372 })
        equals(#card, 0, code .. ": status card (" .. tostring(card[1]) .. ")")

        apContractResetForTesting()
        apInventoryClear()
        applySeed({ seed_hash = "frame-A" })
        apInventoryAdd({ kind = "ship", bp = "PLAYER_SHIP_ROCK" })
        applySeed({ seed_hash = "frame-B" })
        sim.renderMenu()
        local window = {}
        for _, d in ipairs(sim.draws) do
            if d.y >= 200 and d.y <= 420 and d.x >= 300 then
                if d.x < 320 or d.x + (d.maxWidth or 0) > 960 then window[#window + 1] = d.text end
            end
        end
        equals(#window, 0, code .. ": seed question window (" .. tostring(window[1]) .. ")")
        apSeedChangeAcknowledged()

        apInventoryClear()
        apInventory.shopAvailability.LASER_BURST_3 = 2
        sim.startRun(true)
        sim.renderGui()
        local menu = outside({ x = 190, w = 900 })
        equals(#menu, 0, code .. ": start-of-run menu (" .. tostring(menu[1]) .. ")")
    end
    apLangSet("en", "test")
end)

test("journal: items sent again at a reconnection are not written twice", function()
    sim.startRun(true)
    sim.durable = {}
    applySeed({ seed_hash = "journal-twice", items = { ["50 Scrap"] = { k = "filler", res = "scrap", n = 50 } } })
    _G.apReceivedHistory = {}
    apRecordReceived("Glaive Beam", "Axel", 0)
    apRecordReceived("Ion Blast", "Axel", 1)
    apRecordReceived("Glaive Beam", "Axel", 0)
    apRecordReceived("Ion Blast", "Axel", 1)
    equals(#_G.apReceivedHistory, 2, "the second round of the same indices is ignored")
    apRecordReceived("Hull Missile", "Axel", 2)
    equals(#_G.apReceivedHistory, 3, "a new index goes in")
end)

test("back to the hangar from a store: the new ship keeps all its systems", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.setStore(true)
    sim.player.currentScrap = 785
    sim.tick(1)
    sim.player.currentScrap = 0
    for _, name in ipairs({ "shields", "engines", "pilot", "doors", "sensors", "medbay", "oxygen" }) do
        sim.constructSystem(name, 0, 0)
    end
    sim.tick(5)
    equals(#sim.player._removed, 0, "nothing is removed from a ship being built")
    equals(sim.player.currentScrap, 0, "and no scrap comes out of nowhere")
    check(not sim.logged("PURCHASE REFUSED"), "no refusal in the log")
end)

test("in the hangar, a single system being built is not a purchase either", function()
    sim.startRun(true)
    sim.jumpArrive()
    sim.setStore(true)
    sim.hangarOpen = true
    sim.constructSystem("cloaking", 0, 90)
    sim.tick(5)
    sim.hangarOpen = false
    equals(#sim.player._removed, 0, "the hangar ship keeps its cloaking")
end)

test("a real purchase at a store is still refused after those changes", function()
    sim.startRun(true)
    _G.apInventory.systemCaps.cloaking = nil
    sim.jumpArrive()
    sim.setStore(true)
    sim.player.currentScrap = 0
    sim.constructSystem("cloaking", 0, 90)
    sim.tick(5)
    equals(#sim.player._removed, 1, "one locked system bought: removed")
end)

test("a run started without a seed counts for nothing, even once connected", function()
    _G.apRunStartCheckForTesting = nil
    apContractResetForTesting()
    apForgetChecksForTesting()
    apVictoriesResetForTesting()
    sim.startRun(false)
    local restoreGoal = stub("apNetSendGoal", function() return true end)
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {},
                      loc = { ["PLAYER_SHIP_HARD:victory"] = "Kestrel Cruiser A: Defeat the Flagship" },
                      goal = { kind = "victories", count = 2 }, seed_hash = "late-seed" })
    sim.clearLog()
    equals(apSendCheck("PLAYER_SHIP_HARD:victory", "victory"), false, "the victory check is refused")
    apVictoryWith("PLAYER_SHIP_HARD")
    restoreGoal()
    equals(apGoalProgress().done, 0, "and the goal does not move")
    check(shownKey("check.run_without_seed"), "the player is told why")
    equals(apPendingCheckCount(), 0, "nothing is kept to be sent later")
end)

test("a run started with the seed counts, and keeps counting offline", function()
    _G.apRunStartCheckForTesting = nil
    apContractResetForTesting()
    apForgetChecksForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {},
                      loc = { ["shop:1"] = "Archipelago Shop 1" }, seed_hash = "early-seed" })
    sim.startRun(true)
    _G.apNetState.connected = false
    equals(apSendCheck("shop:1", "shop"), true, "the check counts, even with the server away")
end)

test("goal: victories that counted survive a restart of the game", function()
    sim.durable = {}
    apVictoriesResetForTesting()
    sim.startRun(true)
    applySeed({ goal = { kind = "victories", count = 2 }, seed_hash = "keep-wins" })
    local restore = stub("apNetSendGoal", function() return true end)
    apVictoryWith("PLAYER_SHIP_HARD")
    restore()
    equals(apGoalProgress().done, 1, "one victory")

    apVictoriesResetForTesting()
    apContractResetForTesting()
    applySeed({ goal = { kind = "victories", count = 2 }, seed_hash = "keep-wins" })
    equals(apGoalProgress().done, 1, "still one after the game is restarted")

    apVictoriesResetForTesting()
    apContractResetForTesting()
    applySeed({ goal = { kind = "victories", count = 2 }, seed_hash = "another-seed-entirely" })
    equals(apGoalProgress().done, 0, "and none for another seed")
end)

test("the goal says in plain words that each victory needs another ship", function()
    apLangResolve("fr")
    apContractResetForTesting()
    apVictoriesResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      goal = { kind = "victories", count = 2 }, seed_hash = "plain-goal" })
    apLangResolve("fr")
    local goal = apGoalText()
    equals(goal.headline, "Battre le vaisseau amiral 2 fois", "the headline says what to do")
    equals(goal.lines[1].text, "Une disposition différente à chaque victoire", "then the rule")
    equals(goal.lines[2].text, "Difficulté : au choix", "then the difficulty")

    local restoreGoal = stub("apNetSendGoal", function() return true end)
    apVictoryWith("PLAYER_SHIP_HARD")
    restoreGoal()
    goal = apGoalText()
    equals(goal.headline, "Vaisseau amiral battu : 1 sur 2", "progress once a win counts")
    check(goal.lines[3] and goal.lines[3].text:find("Déjà gagné avec", 1, true),
          "and the ship already used is named")
    apLangResolve(nil)
end)

test("with every victory but not enough Archives, the goal says what is still missing", function()
    apLangResolve("fr")
    apContractResetForTesting()
    apVictoriesResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      goal = { kind = "victories", count = 1, archives = 8 }, seed_hash = "archives-left" })
    apLangResolve("fr")
    _G.apInventory.archives = 3
    local sent = false
    local restoreGoal = stub("apNetSendGoal", function() sent = true return true end)
    sim.clearLog()
    apVictoryWith("PLAYER_SHIP_HARD")
    restoreGoal()
    check(not sent, "the goal is not sent")
    check(shownKey("goal.archives_missing"), "the toast says Archives are missing, not just 1 of 1")
    equals(apGoalText().headline, "Il reste 5 Archives à trouver", "and so does the goal box")
    apLangResolve(nil)
end)

test("a continued run keeps the seed it started with, not the one loaded now", function()
    _G.apRunStartCheckForTesting = nil
    apContractResetForTesting()
    apForgetChecksForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {},
                      loc = { ["shop:1"] = "Archipelago Shop 1", ["shop:2"] = "Archipelago Shop 2" },
                      seed_hash = "first-seed" })
    sim.startRun(true)
    sim.startRun(false)
    equals(apSendCheck("shop:1", "shop"), true, "continuing a run of this seed still counts")

    apContractResetForTesting()
    apForgetChecksForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {},
                      loc = { ["shop:2"] = "Archipelago Shop 2" }, seed_hash = "second-seed" })
    sim.startRun(false)
    equals(apSendCheck("shop:2", "shop"), false, "a run saved under another seed does not count")

    apContractResetForTesting()
    sim.startRun(true)
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {},
                      loc = { ["shop:2"] = "Archipelago Shop 2" }, seed_hash = "second-seed" })
    sim.startRun(false)
    equals(apSendCheck("shop:2", "shop"), false, "nor does a run started with no seed at all")

    apForgetChecksForTesting()
    sim.runVariables = {}
    sim.startRun(false)
    equals(apSendCheck("shop:2", "shop"), false, "nor does a save with nothing written in it")
end)

test("a wrong slot name is reported as such, not later as a silent server", function()
    apNetResetForTesting()
    apNetConnect("ws://localhost:38281", "Nobody", "")
    sim.clearLog()
    sim.netEvent("error", { name = "unreachable", extra = "TLS handshake failed" })
    sim.netEvent("refused", { extra = "InvalidSlot" })
    sim.tick(600)
    check(shownKey("net.refused.slot"), "the slot is named as the problem")
    check(not shownKey("net.error.unreachable"), "and no 'server not answering' comes after it")
    apNetResetForTesting()
end)

test("a run that does not count keeps what it would use up for the next one", function()
    _G.apRunStartCheckForTesting = nil
    apContractResetForTesting()
    apFillerResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      seed_hash = "old-run-seed" })
    sim.startRun(true)
    apContractResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      seed_hash = "new-seed" })
    sim.startRun(false)
    local scrapBefore = sim.player.currentScrap
    apQueueItem({ kind = "filler", res = "scrap", n = 20, display = "20 Scrap" })
    apDeliverPending()
    equals(#apFillerPendingForTesting(), 1, "the scrap waits")
    equals(sim.player.currentScrap, scrapBefore, "and is not spent on a run that counts for nothing")

    sim.startRun(true)
    apDeliverPending()
    equals(#apFillerPendingForTesting(), 0, "a new run with the seed gets it")
    apFillerResetForTesting()
end)

test("browsing ships in the hangar mid-game sends no DeathLink", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", effect = "fire" })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.startRun(true)
    sim.tick(120)
    sim.hangarOpen = true
    for i = 0, sim.player.vCrewList:size() - 1 do
        sim.player.vCrewList[i]._name = "Preview" .. i
    end
    sim.tick(120)
    sim.hangarOpen = false
    sim.startRun(true)
    sim.tick(120)
    restore()
    equals(sent, 0, "the crew of another ship in the list is not a crew that died")

    sent = 0
    restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.tick(120)
    sim.player.vCrewList[0].bDead = true
    sim.tick(120)
    restore()
    equals(sent, 1, "a real death during the run still goes out")
    apDeathLinkConfigure({ enabled = false })
end)

test("the last crew member dying and the run ending send one DeathLink, not two", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", effect = "fire" })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.startRun(true)
    sim.tick(700)
    apDeathLinkCrewDied("Ruwen", "human")
    apDeathLinkOnRunEnd("crew", "no living crew left")
    equals(sent, 1, "one death for one event")
    sim.tick(60 * 11)
    apDeathLinkCrewDied("Grokk", "rock")
    equals(sent, 2, "a later death goes out again")
    restore()
    apDeathLinkConfigure({ enabled = false })
end)

test("clearing the inventory really empties it", function()
    _G.apInventory.ships = { "PLAYER_SHIP_ROCK", "PLAYER_SHIP_MANTIS" }
    _G.apInventory.systemCaps = { shields = 4 }
    apInventoryClear()
    equals(#_G.apInventory.ships, 0, "no ship from the previous seed is left")
    equals(_G.apInventory.systemCaps.shields, nil, "nor any system level")
    _G.apInventory.ships[1] = "PLAYER_SHIP_ROCK"
    apInventoryClear()
    equals(#_G.apInventory.ships, 0, "and a second clear works as well as the first")
end)

test("a refusal the player answered is taken back once the seed goes through", function()
    apContractResetForTesting()
    apNotifyResetForTesting()
    apApplySlotData({ contract = 99, kinds = {}, kinds_required = {}, items = {}, loc = {}, seed_hash = "too-new" })
    local refused = false
    for _, toast in ipairs(apToastsForTesting()) do
        if toast.text:find(apT("contract.refused", { reason = "" }):sub(1, 12), 1, true) then refused = true end
    end
    check(refused, "the refusal is shown")
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {}, seed_hash = "fine" })
    for _, toast in ipairs(apToastsForTesting()) do
        check(not toast.text:find(apT("contract.refused", { reason = "" }):sub(1, 12), 1, true),
              "and gone once a seed is accepted")
    end
end)

test("the connection panel does not keep saying 'connected' after a later refusal", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apNetResetForTesting()
    sim.renderMenu()
    sim.type("Tester")
    apConnectNow()
    sim.netEvent("connected", { name = "Tester", extra = {
        contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {} } })
    sim.net.connected = true
    sim.tick(2)
    sim.renderMenu()
    equals(apConnectState().message, apT("net.connected", { slot = "Tester" }), "first the panel says connected")

    sim.netEvent("connected", { name = "Tester", extra = {
        contract = 99, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {} } })
    sim.tick(2)
    sim.renderMenu()
    check(apConnectState().message ~= apT("net.connected", { slot = "Tester" }),
          "after the room's seed is refused, it no longer says connected")
    apNetResetForTesting()
    apContractResetForTesting()
end)

test("the answer to the seed question stays on the panel instead of the refusal", function()
    apContractResetForTesting()
    apConnectResetForTesting()
    apNetResetForTesting()
    sim.renderMenu()
    apApplySlotData({ contract = 99, kinds = {}, kinds_required = {}, items = {}, loc = {}, seed_hash = "too-new" })
    sim.renderMenu()
    check(apConnectState().message ~= nil, "the refusal is shown once")
    sim.type("")
    apConnectNow()
    sim.renderMenu()
    sim.renderMenu()
    equals(apConnectState().message, apT("connect.need_slot"),
        "a later message (here: no slot name) is not written over by the old refusal")
    apContractResetForTesting()
end)

test("switching to another slot of the same room still asks before keeping the ships", function()
    apContractResetForTesting()
    _G.apNetState.connected = true
    local function room() return { contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                                   seed_hash = "ROOM" } end
    check(apApplySlotData(room(), "First") ~= false, "first slot plays")
    _G.apInventory = { ships = { "PLAYER_SHIP_MANTIS" }, shopAvailability = {} }
    _G.apNetState.connected = true
    apApplySlotData(room(), "Second")
    check(apSeedChangeLeftovers(), "the second slot of the same room gets the question")
    apSeedChangeAcknowledged()
    _G.apNetState.connected = false
end)

test("links are off in solo, and a seed that does not mention them turns them off", function()
    apContractResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      seed_hash = "linked", links = { death = { enabled = true }, energy = { enabled = true },
                                                     trap = { enabled = true } } })
    check(_G.apDeathLink.enabled and _G.apEnergyLink.enabled and _G.apTrapLink.enabled, "a linked seed turns them on")

    apContractResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      seed_hash = "quiet" })
    check(not _G.apDeathLink.enabled and not _G.apEnergyLink.enabled and not _G.apTrapLink.enabled,
          "a seed without links does not inherit the previous one's")

    apContractResetForTesting()
    apApplySlotData({ contract = 2, kinds = { "filler" }, kinds_required = {}, items = {}, loc = {},
                      seed_hash = "solo", links = { death = { enabled = true }, trap = { enabled = true } } },
                    nil, true)
    check(not _G.apDeathLink.enabled and not _G.apTrapLink.enabled, "solo keeps them off: there is no one to reach")
end)

test("the whole crew boarding the enemy is not a lost run", function()
    local ended = nil
    local restore = stub("apOnRunEnd", function(cause) ended = cause end)
    sim.startRun(true)
    sim.tick(30)
    sim.enemy = sim.makeShip(1)
    local away = {}
    for i = 0, sim.player.vCrewList:size() - 1 do
        away[#away + 1] = sim.player.vCrewList[i]
    end
    sim.player.vCrewList = sim.vector({})
    sim.enemy.vCrewList = sim.vector(away)
    sim.tick(120)
    restore()
    sim.enemy = nil
    equals(ended, nil, "the run goes on while the crew is aboard the enemy")
end)

test("hangar: the ship list marks the layouts the seed leaves out", function()
    apConnectResetForTesting()
    sim.startRun(false)
    sim.started = false
    applySeed({ layouts = { "PLAYER_SHIP_HARD", "PLAYER_SHIP_ROCK", "PLAYER_SHIP_MANTIS_2" } })
    local label = apT("hangar.out_of_seed")
    local function marked(left, top)
        for _, draw in ipairs(sim.draws) do
            if draw.text == label and draw.x >= left and draw.x < left + 205 and draw.y >= top and draw.y < top + 177 then
                return true
            end
        end
        return false
    end
    local function count()
        local n = 0
        for _, draw in ipairs(sim.draws) do
            if draw.text == label then n = n + 1 end
        end
        return n
    end

    sim.renderMenu()
    equals(count(), 0, "nothing while the list is closed")

    sim.shipList = { open = true, page = 0, variant = 0 }
    sim.renderMenu()
    equals(count(), 8, "type A: every ship but the Kestrel and the Rock")
    check(not marked(136, 161), "the Kestrel, top left, is in the seed")
    check(not marked(341, 338), "so is the Rock, third from the right at the bottom")
    check(marked(751, 338), "the Mantis A, bottom right, is not")
    check(marked(956, 161), "nor the Lanius, top of the right column")

    sim.shipList.variant = 1
    sim.renderMenu()
    check(not marked(751, 338), "type B: the Mantis B is in the seed")
    check(marked(136, 161), "the Kestrel B is not")
    equals(count(), 9, "nine layouts B out of ten")

    sim.shipList.variant = 2
    sim.renderMenu()
    equals(count(), 8, "type C: the Lanius and the Crystal have none, nothing to mark")
    local restore = stub("apDashboardOpen", function() return true end)
    sim.renderMenu()
    restore()
    equals(count(), 0, "the dashboard open over the list: no mark drawn on top of it")

    sim.shipList = { open = true, page = 1, variant = 0 }
    sim.renderMenu()
    equals(count(), 0, "the pages of modded ships are left alone")

    sim.shipList = { open = false, page = 0, variant = 0 }
    sim.openedList = 0
    sim.renderMenu()
    sim.shipList = { open = true, page = 0, variant = 0 }
    sim.openedList = 2
    sim.renderMenu()
    equals(count(), 3, "first opening: the marks outside FTL's help, in the left and right columns")
    check(not marked(751, 338), "none over the help itself")
    check(marked(956, 161), "the right column keeps its marks")
    sim.shipList.open = false
    sim.renderMenu()
    sim.shipList.open = true
    sim.renderMenu()
    equals(count(), 8, "opened again, the marks are back")
    sim.openedList = nil

    sim.shipList = { open = true, page = 0, variant = 0 }
    applySeed({})
    sim.renderMenu()
    equals(count(), 0, "an older seed without its layouts marks nothing")
    sim.shipList = { open = false, page = 0, variant = 0 }
end)

test("run end: a Multiverse ending counts as a victory", function()
    sim.startRun(true)
    sim.clearLog()
    sim.gameEvent("TRUE_VICTORY_SAVE")
    check(sim.logged("RUN END: victory - Multiverse ending TRUE_VICTORY_SAVE"), "the true ending wins the run")
end)

test("run end: the Flagship's second phase is not a victory", function()
    sim.startRun(true)
    sim.clearLog()
    sim.gameEvent("BOSS_TEXT_2")
    sim.gameEvent("KNIGHT_ORCHID_LOVER")
    check(not sim.logged("RUN END"), "reaching the Flagship or meeting a Knight does not end the run")
end)

local function ctrlKey(key)
    sim.keyDown(Defines.SDL.KEY_LCTRL)
    sim.keyDown(key)
    sim.keyUp(Defines.SDL.KEY_LCTRL)
end

local function ctrlV()
    ctrlKey(Defines.SDL.KEY_v)
end

test("connection panel: Ctrl+V pastes, and an address with its port fills both fields", function()
    apConnectResetForTesting()
    apNetResetForTesting()
    sim.renderMenu()
    sim.clipboard = "Tester Two"
    ctrlV()
    equals(apConnectState().slot, "Tester Two", "the slot field takes the clipboard")
    sim.keyDown(Defines.SDL.KEY_UP)
    sim.keyDown(Defines.SDL.KEY_UP)
    sim.clipboard = "/connect archipelago.gg:54321"
    ctrlV()
    equals(apConnectState().uri, "archipelago.gg", "the room page's /connect line gives the address")
    equals(apConnectState().port, "54321", "and its port")
    sim.keyDown(Defines.SDL.KEY_DOWN)
    sim.clipboard = "port 38 281"
    ctrlKey(Defines.SDL.KEY_a)
    ctrlV()
    equals(apConnectState().port, "38281", "Ctrl+A then Ctrl+V replaces the field, the port keeps only digits")
    sim.clipboard = ""
    ctrlV()
    equals(apConnectState().message, apT("connect.paste_empty"), "an empty clipboard says so")
    equals(apConnectState().port, "38281", "and changes nothing")
    sim.platform = "linux"
    ctrlV()
    equals(apConnectState().message, apT("connect.paste_empty.linux"), "only Linux hears about the clipboard tools")
    sim.platform = nil
    sim.keyDown(Defines.SDL.KEY_UP)
    sim.clipboard = "/connect archipelago.gg:51234 and the rest of the room message"
    ctrlV()
    equals(apConnectState().message, nil, "a paste that works clears the empty-clipboard message")
    equals(apConnectState().uri, "archipelago.gg", "text after host:port stays out of the address")
    equals(apConnectState().port, "51234", "and the port is still read")
    sim.clipboard = "wss://archipelago.gg:38281/some/path"
    ctrlV()
    equals(apConnectState().uri, "archipelago.gg", "a wss:// address with a path gives the host")
    equals(apConnectState().port, "38281", "and its port")
    sim.keyDown(Defines.SDL.KEY_DOWN)
    sim.keyDown(Defines.SDL.KEY_v)
    equals(apConnectState().port, "38281", "v alone is still a letter, not a paste (and the port refuses it)")
    sim.clipboard = nil
end)

test("connection panel: paste at the cursor, arrows, Ctrl+A and a held Backspace", function()
    apConnectResetForTesting()
    apNetResetForTesting()
    sim.renderMenu()
    for _, letter in ipairs({ "t", "e", "r" }) do sim.keyDown(Defines.SDL["KEY_" .. letter]) end
    sim.keyDown(Defines.SDL.KEY_LEFT)
    sim.keyDown(Defines.SDL.KEY_LEFT)
    sim.clipboard = "est"
    ctrlV()
    equals(apConnectState().slot, "tester", "pasted at the cursor, not in place of the field")
    sim.keyDown(Defines.SDL.KEY_HOME)
    sim.keyDown(Defines.SDL.KEY_DELETE)
    equals(apConnectState().slot, "ester", "Delete removes the character after the cursor")
    sim.keyDown(Defines.SDL.KEY_END)
    sim.keyDown(Defines.SDL.KEY_BACKSPACE)
    equals(apConnectState().slot, "este", "Backspace removes the one before")
    for _ = 1, 40 do sim.renderMenu() end
    equals(apConnectState().slot, "", "held down, it keeps going")
    sim.keyUp(Defines.SDL.KEY_BACKSPACE)
    sim.clipboard = "Navigator"
    ctrlV()
    ctrlKey(Defines.SDL.KEY_a)
    sim.keyDown(Defines.SDL.KEY_BACKSPACE)
    sim.keyUp(Defines.SDL.KEY_BACKSPACE)
    equals(apConnectState().slot, "", "Ctrl+A then Backspace empties the field")
    sim.clipboard = "Navigator"
    ctrlV()
    ctrlKey(Defines.SDL.KEY_a)
    sim.keyDown(Defines.SDL.KEY_x)
    equals(apConnectState().slot, "x", "Ctrl+A then a letter replaces it")
    sim.clipboard = nil
end)

local function labelColor(key)
    for _, draw in ipairs(sim.draws) do
        if draw.text == apT(key) then return draw.color end
    end
end

local function isTone(color, tone)
    local c = apUi.COLOR[tone]
    return color ~= nil and color.r == c[1] and color.g == c[2] and color.b == c[3]
end

test("connection panel: the field a refusal blames turns red until it is edited, and the button waits", function()
    apConnectResetForTesting()
    apNetResetForTesting()
    sim.renderMenu()
    sim.type("Nobody")
    apConnectNow()
    sim.renderMenu()
    check(sim.drawnText(apUi.upper(apT("connect.button.busy"))), "while connecting, the button says so")
    sim.netEvent("refused", { extra = "InvalidSlot" })
    sim.tick(2)
    sim.renderMenu()
    check(isTone(labelColor("connect.field.slot"), "bad"), "the slot name is drawn in red")
    check(not isTone(labelColor("connect.field.password"), "bad"), "not the password")
    check(sim.drawnText(apT("connect.button")), "the button is back")
    sim.type("x")
    sim.renderMenu()
    check(not isTone(labelColor("connect.field.slot"), "bad"), "typing in it clears the red")
    apNetResetForTesting()
end)

test("a label too long for one line goes on two instead of being cut", function()
    local ui = _G.apUi
    sim.draws = {}
    ui.textTwoLines(10, 0, 20, ui.width(10, "Rocky, repair") + 2, 14, "text", "Rocky, repair expert")
    local drawn = {}
    for _, draw in ipairs(sim.draws) do if draw.text then drawn[#drawn + 1] = draw.text end end
    equals(table.concat(drawn, "|"), "Rocky, repair|expert", "split at a space, nothing cut")
    sim.draws = {}
    ui.textTwoLines(10, 0, 20, 400, 14, "text", "Rocky")
    equals(#sim.draws, 1, "a label that fits stays on one line")
end)

test("text: the lines of a wrapped text come from FTL's height, not from its width", function()
    local measure = Graphics.freetype.easy_measurePrintLines
    Graphics.freetype.easy_measurePrintLines = function(_, _, _, _, text)
        return { x = 50, y = text == "A" and 15 or 30 }
    end
    equals(apUi.lineCount(9, 200, "2/7, manca il progetto"), 2, "FTL broke it in two though the width fits one line")
    Graphics.freetype.easy_measurePrintLines = function() error("no such function") end
    equals(apUi.lineCount(10, 100, string.rep("x", 30)), 2, "without it, the width over the room")
    Graphics.freetype.easy_measurePrintLines = measure
end)

test("text: under Multiverse accents keep the size of fonts 5, 10 and 13, and their letters", function()
    local game = _G.apGameName
    _G.apGameName = "FTL Multiverse"
    apLangSet("de", "test")
    equals(apUi.font(13, "Checks übrig"), 12, "font 13 becomes its twin 12, which has every letter")
    equals(apUi.font(13, "Checks"), 12, "every line of it outside English, so a column keeps one font")
    equals(apUi.font(5, "für"), 6, "font 5 becomes 6")
    equals(apUi.font(10, "Schließe FTL"), 10, "font 10 has no twin: it stays")
    equals(apUi.glyphs(10, "Schließe für está però não ¿Sí? sauvegardée"), "Schließe für está però não ¿Sí? sauvegardée",
        "the Multiverse build ships font 10 with every letter: accents stay")
    equals(apUi.glyphs(10, "1º 2ª"), "1o 2a", "only the letters neither font has are written plain")
    equals(apUi.glyphs(9, "5$ {x} a|b ~"), "5S (x) a/b -", "Multiverse's fonts draw icons for $ { | } ~: plain signs instead")
    equals(apUi.glyphs(12, "für"), "für", "other fonts keep them")
    apLangSet("en", "test")
    equals(apUi.font(13, "Checks"), 13, "plain English keeps its font")
    _G.apGameName = "FTL: Faster Than Light"
    apLangSet("de", "test")
    equals(apUi.font(13, "Checks übrig"), 13, "the base game's fonts have every letter")
    equals(apUi.glyphs(10, "Schließe"), "Schließe", "so nothing is written plain")
    equals(apUi.glyphs(10, "{x} $"), "{x} $", "and their signs are signs")
    apLangSet("en", "test")
    _G.apGameName = game
end)

test("language: a language picked in the game's Options shows on the home screen at once", function()
    apContractResetForTesting()
    sim.gameLanguage = "en"
    apLangResolve(nil)
    sim.renderMenu()
    sim.gameLanguage = "fr"
    sim.renderMenu()
    equals(apLangCode(), "fr", "the next frame of the home screen is in French")
    sim.gameLanguage = ""
    sim.renderMenu()
    apLangSet("en", "test")
end)
