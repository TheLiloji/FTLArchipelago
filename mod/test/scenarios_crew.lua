local function sendsFor(key)
    local n = 0
    for _, line in ipairs(sim.log) do
        if line:find("CHECK " .. key, 1, true) then n = n + 1 end
    end
    return n
end

local function seedWithSpecies()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = {
        ["crew:human"] = "First Human aboard",
        ["crew:energy"] = "First Zoltan aboard",
        ["crew:slug"] = "First Slug aboard",
        ["crew:mantis"] = "First Mantis aboard",
    } })
end

test("crew: starting species are not free checks", function()
    seedWithSpecies()
    sim.startRun(true)
    sim.tick(1)
    sim.jumpArrive()
    check(not apCheckAlreadySent("crew:human"), "humans were already there at the start")
    check(not apCheckAlreadySent("crew:energy"), "so was the Zoltan")
end)

test("crew: the first recruit of a new species sends its check", function()
    seedWithSpecies()
    sim.startRun(true)
    sim.tick(1)
    sim.player:AddCrewMemberFromString("Sluggo", "slug", false, 0)
    sim.jumpArrive()
    check(apCheckAlreadySent("crew:slug"), "the recruited Slug counts on the next jump")
    equals(sendsFor("crew:slug"), 1, "only one send")
    sim.jumpArrive()
    equals(sendsFor("crew:slug"), 1, "the next jump does not resend it")
end)

test("crew: an intruder or a dead crew member does not count", function()
    seedWithSpecies()
    sim.startRun(true)
    sim.tick(1)
    sim.player:AddCrewMemberFromString("Pirate", "mantis", true, 0)
    local dead = sim.player:AddCrewMemberFromString("Sluggo", "slug", false, 0)
    dead.bDead = true
    sim.jumpArrive()
    check(not apCheckAlreadySent("crew:mantis"), "a boarding Mantis is not a recruit")
    check(not apCheckAlreadySent("crew:slug"), "an already dead recruit does not count")
end)

test("received crew member: comes aboard and enters the catalog", function()
    apInventoryClear()
    sim.startRun(true)
    local before = sim.player.vCrewList:size()
    apQueueItem({ kind = "crew", race = "energy", skill = "shields", display = "Zoltan Shield Expert" })
    drain()
    equals(sim.player.vCrewList:size(), before + 1, "one more crew member aboard")
    local recruit = sim.player.vCrewList[sim.player.vCrewList:size() - 1]
    equals(recruit.species, "energy", "it's a Zoltan")
    equals(recruit.maitrises[1], 2, "shields expert")
    equals(#apInventory.crew, 1, "and it waits in the start-of-run menu")
end)

test("received crew member, full crew: waits for a free seat and in the menu, nothing lost", function()
    apInventoryClear()
    sim.startRun(true)
    sim.player._crewCap = 0
    apQueueItem({ kind = "crew", race = "mantis", display = "Mantis Crew" })
    drain()
    equals(#apInventory.crew, 1, "the catalog keeps it")
    check(shownKey("crew.waiting"), "and the player knows it waits for a seat")
    equals(apOwedCrewCount(), 1, "and it is counted for the dashboard")
    local before = sim.player.vCrewList:size()
    sim.player._crewCap = nil
    sim.tick(61)
    equals(sim.player.vCrewList:size(), before + 1, "a seat frees up: the Mantis comes aboard")
    equals(sim.player.vCrewList[sim.player.vCrewList:size() - 1].species, "mantis", "the right race")
    check(shownKey("crew.seated"), "and the player is told")
    sim.tick(61)
    equals(sim.player.vCrewList:size(), before + 1, "only once")
end)

test("progressive crew member, full crew: the first copy comes aboard once someone leaves", function()
    apInventoryClear()
    sim.startRun(true)
    local size = sim.player.vCrewList:size()
    sim.player._crewCap = size
    apQueueItem({ kind = "filler", res = "crew", n = 1 })
    apQueueItem({ kind = "crew", race = "crystal", tiers = 3, display = "Progressive Crystal Crew" })
    drain()
    check(shownKey("crew.waiting"), "the Crystal waits for a seat")
    sim.player.vCrewList[0].bDead = true
    drain()
    sim.tick(61)
    local crystals = 0
    for i = 0, sim.player.vCrewList:size() - 1 do
        if sim.player.vCrewList[i].species == "crystal" then crystals = crystals + 1 end
    end
    equals(crystals, 0, "one seat: the crew member queued first takes it")
    sim.player.vCrewList[1].bDead = true
    sim.tick(61)
    for i = 0, sim.player.vCrewList:size() - 1 do
        if sim.player.vCrewList[i].species == "crystal" and not sim.player.vCrewList[i].bDead then
            crystals = crystals + 1
        end
    end
    equals(crystals, 1, "a second seat: the Crystal comes aboard")
    sim.player._crewCap = nil
end)

local function cloneBayRun(cloned, trigger)
    apDeathLinkConfigure({ enabled = true, trigger = trigger or "both", cloned = cloned, graceSeconds = 0 })
    local sent = { n = 0 }
    sent.restore = stub("apNetSendDeath", function() sent.n = sent.n + 1 return true end)
    sim.startRun(true)
    sim.player._systemsHeld = { [13] = true }
    sim.tick(60)
    local member = sim.player.vCrewList[0]
    member.health.first = 0
    sim.tick(30)
    member.bDead = true
    sim.tick(30)
    table.remove(sim.player.vCrewList._store, 1)
    sim.cloneQueue = { member }
    sim.tick(60)
    return sent, member
end

test("DeathLink: a crew member the Clone Bay brings back is not a death", function()
    local sent, member = cloneBayRun(false)
    equals(sent.n, 0, "waiting in the Clone Bay: nothing yet")
    member.bDead = false
    member.health.first = 100
    sim.cloneQueue = {}
    sim.player.vCrewList:push_back(member)
    sim.tick(60)
    sent.restore()
    equals(sent.n, 0, "back on board: no death")
end)

test("DeathLink: the whole crew waiting in the Clone Bay is not a lost run", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", cloned = false, graceSeconds = 0 })
    local sent = { n = 0 }
    sent.restore = stub("apNetSendDeath", function() sent.n = sent.n + 1 return true end)
    sim.startRun(true)
    sim.player._systemsHeld = { [13] = true }
    sim.tick(60)
    local crew = {}
    for i = 0, sim.player.vCrewList:size() - 1 do
        crew[#crew + 1] = sim.player.vCrewList[i]
        sim.player.vCrewList[i].health.first = 0
    end
    sim.tick(30)
    for _, member in ipairs(crew) do
        member.bDead = true
    end
    sim.clearLog()
    sim.tick(30)
    sim.player.vCrewList = sim.vector({})
    sim.cloneQueue = crew
    sim.tick(120)
    check(not sim.logged("RUN END"), "everyone in the Clone Bay: the run is not over")
    equals(sent.n, 0, "and no DeathLink")
    sim.cloneQueue = {}
    sim.tick(300)
    sent.restore()
    check(sim.logged("RUN END: crew"), "the Clone Bay empty with nobody back: now it is lost")
    sim.player._systemsHeld = nil
end)

test("DeathLink: a crew member the Clone Bay loses is a death", function()
    local sent = cloneBayRun(false)
    sim.cloneQueue = {}
    sim.tick(60)
    sent.restore()
    equals(sent.n, 1, "gone from the Clone Bay without coming back: the death goes out")
end)

test("DeathLink: with cloned crew counted, a death in the Clone Bay goes out at once", function()
    local sent = cloneBayRun(true)
    sent.restore()
    equals(sent.n, 1, "the option counts every crew death")
end)

test("DeathLink: a run lost while a crew member waits in the Clone Bay sends that death", function()
    local sent = cloneBayRun(false, "crew_death")
    apOnRunEnd("crew", "no living crew left")
    sent.restore()
    equals(sent.n, 1, "the crew member will never come back")
end)

test("DeathLink: a seed without the clone option does not keep the last seed's", function()
    apDeathLinkConfigure({ cloned = true })
    apContractResetForTesting()
    applySeed({ links = { death = { enabled = true, trigger = "both", effect = "fire" } } })
    equals(_G.apDeathLink.cloned, false, "back to the default")
end)

test("DeathLink: a temporary crew member who fades away is not a death", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", cloned = false, graceSeconds = 0 })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.startRun(true)
    local projection = sim.player:AddCrewMemberFromString("Projection", "human", false, 0, false, false)
    projection.extend.deathTimer = {}
    local hologram = sim.player:AddCrewMemberFromString("Hologram", "zoltan_osmian_hologram", false, 0, false, false)
    hologram.extend.noSlot = true
    sim.tick(60)
    projection.bDead = true
    hologram.bDead = true
    sim.tick(60)
    table.remove(sim.player.vCrewList._store)
    table.remove(sim.player.vCrewList._store)
    sim.tick(60)
    restore()
    equals(sent, 0, "a projection or a hologram running out is not a crew member lost")
end)

test("DeathLink: without a Clone Bay, a crew member lying dead aboard is a death at once", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", cloned = false, graceSeconds = 0 })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.startRun(true)
    sim.tick(60)
    sim.player.vCrewList[0].health.first = 0
    sim.tick(30)
    sim.player.vCrewList[0].bDead = true
    sim.tick(30)
    restore()
    equals(sent, 1, "no Clone Bay to wait for")
end)

test("DeathLink: a run loaded with a crew member in the Clone Bay still counts their loss", function()
    apDeathLinkConfigure({ enabled = true, trigger = "both", cloned = false, graceSeconds = 0 })
    local sent = 0
    local restore = stub("apNetSendDeath", function() sent = sent + 1 return true end)
    sim.player._systemsHeld = { [13] = true }
    local member = sim.player.vCrewList[0]
    member.bDead = true
    table.remove(sim.player.vCrewList._store, 1)
    sim.cloneQueue = { member }
    sim.startRun(false)
    sim.tick(60)
    equals(sent, 0, "waiting in the Clone Bay")
    sim.cloneQueue = {}
    sim.tick(60)
    restore()
    equals(sent, 1, "lost for good: the death goes out")
end)

test("contract: an unloaded seed forgets its layouts", function()
    apContractResetForTesting()
    applySeed({ layouts = { "PLAYER_SHIP_HARD" } })
    check(not apLayoutInSeed("PLAYER_SHIP_ROCK"), "the Rock is not in this seed")
    apContractUnload()
    check(apLayoutInSeed("PLAYER_SHIP_ROCK"), "no seed, no filter")
end)

test("crew: a recruit of a species already aboard at the start counts too", function()
    seedWithSpecies()
    sim.startRun(true)
    sim.tick(1)
    check(not apCheckAlreadySent("crew:human"), "the Kestrel's own humans are not recruits")
    sim.player:AddCrewMemberFromString("Hired Hand", "human", false, 0)
    sim.jumpArrive()
    check(apCheckAlreadySent("crew:human"), "a human bought for the Kestrel's human crew sends First Human aboard")
end)

test("crew: a Multiverse kind of a race counts as that race", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = {
        ["crew:human"] = "First Human aboard",
        ["crew:engi"] = "First Engi aboard",
        ["crew:energy"] = "First Zoltan aboard",
        ["crew:anaerobic"] = "First Lanius aboard",
    } })
    sim.startRun(true)
    sim.tick(1)
    sim.player:AddCrewMemberFromString("Alex", "engi_separatist", false, 0)
    sim.player:AddCrewMemberFromString("Monk", "zoltan_monk", false, 0)
    sim.player:AddCrewMemberFromString("Welder", "lanius_welder", false, 0)
    sim.jumpArrive()
    check(apCheckAlreadySent("crew:engi"), "a Separatist Engi sends First Engi aboard")
    check(apCheckAlreadySent("crew:energy"), "a Zoltan Monk sends First Zoltan aboard")
    check(apCheckAlreadySent("crew:anaerobic"), "a Lanius Welder sends First Lanius aboard")
end)

test("crew: each Multiverse character who joins gives one free hint per seed, a new run does not repeat it", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    sim.durable = {}
    applySeed({ seed_hash = "characters", loc = { ["crew:engi"] = "First Engi aboard" } })
    local hints = 0
    local restore = stub("apHintPurchase", function() hints = hints + 1; return true end)
    sim.startRun(true)
    sim.tick(1)
    sim.player:AddCrewMemberFromString("Turzil", "unique_turzil", false, 0)
    sim.player:AddCrewMemberFromString("Bob", "engi", false, 0)
    sim.jumpArrive()
    equals(hints, 1, "Turzil gives a hint, an ordinary Engi does not")
    check(shownKey("crew.character.hint", { name = "Turzil" }), "and the player is told who knew")

    sim.startRun(true)
    sim.tick(1)
    sim.player:AddCrewMemberFromString("Turzil", "unique_turzil", false, 0)
    sim.player:AddCrewMemberFromString("Tully", "unique_tully", false, 0)
    sim.jumpArrive()
    equals(hints, 2, "met again in a new run, Turzil gives nothing more; Tully, met for the first time, does")
    restore()
end)

test("crew: multiverse_characters sends each character's own check, a variant counting for its character", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    sim.durable = {}
    applySeed({ seed_hash = "recruits", loc = { ["char:unique_ellie"] = "Recruit Ellie",
                                                ["char:unique_turzil"] = "Recruit Turzil" } })
    local restore = stub("apHintPurchase", function() return false end)
    sim.startRun(true)
    sim.tick(1)
    sim.player:AddCrewMemberFromString("Ellie", "unique_ellie_lvl3", false, 0)
    sim.jumpArrive()
    check(apCheckAlreadySent("char:unique_ellie"), "Ellie at level 3 sends Recruit Ellie")
    check(not apCheckAlreadySent("char:unique_turzil"), "Turzil has not joined")
    restore()
end)

test("crew: a species of no race stays itself", function()
    equals(apRaceFamily("human_soldier"), "human", "a Multiverse soldier is a human")
    equals(apRaceFamily("crystal"), "crystal", "a base race is unchanged")
    equals(apRaceFamily("technolanius"), "technolanius", "a name that only contains a race is not that race")
    equals(apRaceFamily("eldritch_spawn"), "eldritch_spawn", "a species with no race of the seed stays as is")
    equals(apRaceFamily("orchid_vampweed"), "orchid", "a Multiverse race keeps its variants too")
    equals(apRaceFamily("phantom_goul_alpha"), "phantom", "however long the variant's name")
end)

test("crew: a race the text library lacks takes its name from its crew blueprint", function()
    sim.crewTitles = { orchid = "Orchid Floral" }
    equals(apRaceLabel("orchid"), "Orchid Floral", "Multiverse writes it in the blueprint")
    equals(apRaceLabel("nothing_known"), "nothing_known", "no title anywhere: the id itself")
    sim.crewTitles = nil
end)

test("crew: a Multiverse unique crew member counts as its race", function()
    apContractResetForTesting()
    apForgetChecksForTesting()
    applySeed({ loc = {
        ["crew:human"] = "First Human aboard",
        ["crew:engi"] = "First Engi aboard",
        ["crew:pony"] = "First Pony aboard",
    } })
    sim.startRun(true)
    sim.tick(1)
    sim.player:AddCrewMemberFromString("Turzil", "unique_turzil", false, 0)
    sim.player:AddCrewMemberFromString("Jerry", "unique_jerry_pony", false, 0)
    sim.player:AddCrewMemberFromString("Gnome", "unique_gnome", false, 0)
    sim.jumpArrive()
    check(apCheckAlreadySent("crew:engi"), "Turzil, an Engi, sends First Engi aboard")
    check(apCheckAlreadySent("crew:pony"), "Jerry, a Pony, sends First Pony aboard: a Multiverse race")
    check(not apCheckAlreadySent("crew:gnome"), "a unique crew member of no race of the seed sends nothing")
    sim.player:AddCrewMemberFromString("Tully", "unique_tully", false, 0)
    sim.jumpArrive()
    check(apCheckAlreadySent("crew:human"), "Tully, a Human, sends First Human aboard")
end)

local function joins(name)
    local member = sim.player:AddCrewMemberFromString(name, "human", false, 0, false, false)
    sim.tick(30)
    return member
end

test("crew names: new crew is named after the other players, then keeps FTL's names", function()
    apCrewNamesConfigure("multiworld", { "Nina", "Bérénice", "Berserker" })
    sim.startRun(true)
    sim.player.vCrewList = sim.vector({ sim.makeCrew("Ash", "human", 0) })
    sim.tick(30)
    local captain = sim.player.vCrewList[0]
    equals(captain:GetName(), "Nina", "a new run: the starting crew takes a player's name too")
    equals(joins("Kazu"):GetName(), "Berserker", "the next one the next player's, skipping a name FTL cannot draw")
    equals(joins("Hara"):GetName(), "Hara", "once every player is aboard, FTL's names come back")
    sim.startRun(false)
    sim.player.vCrewList = sim.vector({ sim.makeCrew("Ash", "human", 0) })
    sim.tick(30)
    equals(sim.player.vCrewList[0]:GetName(), "Ash", "a continued run keeps the names it was saved with")
    equals(joins("Lio"):GetName(), "Nina", "and its recruits still get a name")
end)

test("crew names: a Multiverse unique character keeps its name", function()
    apCrewNamesConfigure("multiworld", { "Nina" })
    sim.startRun(true)
    sim.player.vCrewList = sim.vector({ sim.makeCrew("Tully", "unique_tully", 0) })
    sim.tick(30)
    equals(sim.player.vCrewList[0]:GetName(), "Tully", "a character of the story")
    equals(joins("Ruwen"):GetName(), "Nina", "the name goes to the next recruit")
    apCrewNamesConfigure("multiworld", {})
end)

test("crew names: the team comes after the players, only when asked", function()
    apCrewNamesConfigure("multiworld_and_team", { "Nina" })
    sim.startRun(true)
    sim.player.vCrewList = sim.vector({ sim.makeCrew("Ash", "human", 0) })
    sim.tick(30)
    equals(sim.player.vCrewList[0]:GetName(), "Nina", "players first")
    equals(joins("Kazu"):GetName(), "Liloji", "then the team")
    apCrewNamesConfigure("vanilla", { "Nina" })
    sim.startRun(true)
    sim.tick(30)
    equals(joins("Hara"):GetName(), "Hara", "vanilla keeps FTL's names")
    apCrewNamesConfigure("multiworld", {})
end)

test("crew names: a hologram or a drone keeps its name", function()
    apCrewNamesConfigure("multiworld", { "Nina" })
    sim.startRun(false)
    sim.tick(30)
    local hologram = sim.player:AddCrewMemberFromString("Hologram", "human", false, 0, false, false)
    hologram.extend.deathTimer = {}
    local drone = sim.player:AddCrewMemberFromString("Drone", "repair", false, 0, false, false)
    drone.IsDrone = function() return true end
    sim.tick(30)
    equals(hologram:GetName(), "Hologram", "a projection is not a recruit")
    equals(drone:GetName(), "Drone", "nor a drone")
    equals(joins("Ruwen"):GetName(), "Nina", "the name waits for a real recruit")
    apCrewNamesConfigure("multiworld", {})
end)

local function deathLinkRun()
    apDeathLinkConfigure({ enabled = true, trigger = "both", cloned = false, graceSeconds = 0 })
    local sent = { n = 0 }
    sent.restore = stub("apNetSendDeath", function() sent.n = sent.n + 1 return true end)
    sim.startRun(true)
    sim.tick(60)
    return sent
end

test("DeathLink: an event that takes a crew member away (the Engi virus) is not a death", function()
    local sent = deathLinkRun()
    table.remove(sim.player.vCrewList._store, 1)
    sim.tick(60)
    sent.restore()
    equals(sent.n, 0, "gone from the list without dying first")
end)

test("DeathLink: a Multiverse crew member turned into another race is not a death", function()
    local sent = deathLinkRun()
    local old = table.remove(sim.player.vCrewList._store, 1)
    sim.player:AddCrewMemberFromString(old._name, "rock", false, 0, false, false)
    sim.tick(60)
    sent.restore()
    equals(sent.n, 0, "the same crew member under a new race")
end)

test("DeathLink: a crew member left on the enemy ship when it goes is a death", function()
    local sent = deathLinkRun()
    sim.player.vCrewList[0].currentShipId = 1
    sim.tick(60)
    table.remove(sim.player.vCrewList._store, 1)
    sim.tick(300)
    sent.restore()
    equals(sent.n, 1, "boarders lost with the enemy ship")
end)

test("DeathLink: a crew member teleporting back from the enemy ship is not a death", function()
    local sent = deathLinkRun()
    local member = sim.player.vCrewList[0]
    member.currentShipId = 1
    sim.tick(60)
    table.remove(sim.player.vCrewList._store, 1)
    sim.tick(120)
    equals(sent.n, 0, "on neither ship during the teleport: nothing yet")
    member.currentShipId = 0
    table.insert(sim.player.vCrewList._store, member)
    sim.tick(300)
    sent.restore()
    equals(sent.n, 0, "back aboard: nobody died")
end)

test("DeathLink: a crew member seen dead on the enemy ship does not wait for the teleport delay", function()
    local sent = deathLinkRun()
    local member = sim.player.vCrewList[0]
    member.currentShipId = 1
    sim.tick(60)
    member.health.first = 0
    sim.tick(30)
    table.remove(sim.player.vCrewList._store, 1)
    sim.tick(30)
    sent.restore()
    equals(sent.n, 1, "seen dying: it goes out at once")
end)

test("DeathLink: turned off from the dashboard, nothing goes out or comes in, and the choice is kept", function()
    local sent = deathLinkRun()
    check(apDeathLinkToggle(), "the seed lets the player choose")
    equals(_G.apDeathLink.enabled, false, "off")
    sim.tick(60)
    local member = sim.player.vCrewList[0]
    member.health.first = 0
    sim.tick(30)
    member.bDead = true
    sim.tick(30)
    table.remove(sim.player.vCrewList._store, 1)
    sim.tick(60)
    equals(sent.n, 0, "no death sent")
    equals(apDeathLinkReceive("Other", "fell"), false, "no death received")
    apDeathLinkConfigure({ enabled = true })
    equals(_G.apDeathLink.enabled, false, "still off after a reconnection")
    equals(_G.apDeathLink.offered, true, "the dashboard still shows it")
    check(apDeathLinkToggle(), "and back on")
    equals(_G.apDeathLink.enabled, true, "on again")
    sent.restore()
end)

test("DeathLink: a seed that forbids the toggle stays as it is", function()
    apDeathLinkConfigure({ enabled = true, toggle = false })
    equals(apDeathLinkToggle(), false, "refused")
    equals(_G.apDeathLink.enabled, true, "still on")
    apDeathLinkConfigure({ toggle = true })
end)

local trapLog = {}

local function trapStubs()
    trapLog = {}
    local aimed = stub("apNetSendTrapTo", function(slot, name)
        trapLog[#trapLog + 1] = { "SendTrapTo", slot = slot, name = name }
        return true
    end)
    local whole = stub("apNetSendTrap", function(name)
        trapLog[#trapLog + 1] = { "SendTrap", name = name }
        return true
    end)
    return function() aimed() whole() end
end

test("a pact lands on one FTL player, never on the whole link", function()
    _G.apTrapLink.enabled = true
    apTrapLinkForgetPartner()
    apTrapLinkPartner("Nina", true, 2)
    apTrapLinkPartner("Bers", true, 3)
    local restore = trapStubs()
    check(apTrapLinkSendToOne("Archipelago Deal"), "sent")
    restore()
    local calls = trapLog
    equals(#calls, 1, "one trap")
    equals(calls[1][1], "SendTrapTo", "aimed")
    check(calls[1].slot == 2 or calls[1].slot == 3, "at a partner")
    _G.apTrapLink.enabled = false
    apTrapLinkForgetPartner()
end)

test("a pact goes through the link when only other games were seen on it", function()
    _G.apTrapLink.enabled = true
    apTrapLinkForgetPartner()
    apTrapLinkReceive("Other game", "Ice Trap")
    local restore = trapStubs()
    check(apTrapLinkSendToOne("Archipelago Deal"), "sent")
    restore()
    local calls = trapLog
    equals(#calls, 1, "one trap")
    equals(calls[1][1], "SendTrap", "through the link")
    _G.apTrapLink.enabled = false
    apTrapLinkForgetPartner()
end)

test("a partner not heard for ten minutes is not aimed at any more", function()
    _G.apTrapLink.enabled = true
    apTrapLinkForgetPartner()
    apTrapLinkPartner("Nina", true, 2)
    apTrapLinkAgePartner(601)
    local restore = trapStubs()
    equals(apTrapLinkSendToOne("Archipelago Deal"), false, "no one left: the pact comes back")
    restore()
    equals(#trapLog, 0, "nothing sent")
    _G.apTrapLink.enabled = false
    apTrapLinkForgetPartner()
end)

test("a race a mod calls differently is recruited under the game's own name", function()
    sim.startRun(true)
    _G.apRaceNames = { anaerobic = "lanius" }
    local before = sim.player.vCrewList:size()
    check(apRecruitCrew("anaerobic"), "recruited")
    equals(sim.player.vCrewList[before].species, "lanius", "the game's own race")
    _G.apRaceNames = nil
end)

test("locked shops: a new sector's reset does not bring back what the seed locked", function()
    sim.weaponBlueprints.LOCK_TEST = 3
    sim.resetBlueprints()
    sim.net.shopLocks = {}
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apShopForgetSeed()
    apShopConfigure({ mode = "locked", deliver = false, baseline = { "LOCK_TEST" } })
    sim.startRun(true)
    local desc = sim.rarityFor("LOCK_TEST", 3)
    equals(sim.net.shopLocks.LOCK_TEST, true, "the stores leave it out")
    equals(desc.rarity, 3, "never a rarity of 0: a whole family at 0 crashes the game")
    equals(desc.baseRarity, 3, "in both fields")
    sim.newSectorRarities()
    equals(sim.net.shopLocks.LOCK_TEST, true, "a new map changes nothing to the lock")
    apApplyShopItem({ bp = "LOCK_TEST", n = 1, noDelivery = true })
    equals(sim.net.shopLocks.LOCK_TEST, nil, "received: on sale")
    check(desc.rarity > 0, "and in the random picks")
    sim.newSectorRarities()
    equals(desc.rarity, 3, "a received item survives the reset")
    sim.newSectorRarities({ LOCK_TEST = 0 })
    sim.tick(1)
    equals(desc.rarity, 3, "and the sector's own list, from the next tick")
    apShopForgetSeed()
    equals(desc.rarity, 3, "a new seed gets the game's rarity back")
    equals(desc.baseRarity, 3, "in both fields")
    _G.apShopConfig.mode = "rarity_boost"
    _G.apShopConfig.baseline = {}
end)

test("a system without its blueprint stays off the store shelves until it comes in", function()
    sim.resetBlueprints()
    sim.net.shopLocks = {}
    local unlocked, loaded = _G.apSystemUnlocked, _G.apSeedLoaded
    local owned = {}
    _G.apSystemUnlocked = function(name) return owned[name] == true end
    _G.apSeedLoaded = function() return true end
    _G.apInventory = { ships = {}, shopAvailability = {} }
    apApplyShopRules()
    equals(sim.net.shopLocks.cloaking, true, "locked")
    owned.cloaking = true
    sim.tick(60)
    equals(sim.net.shopLocks.cloaking, nil, "the blueprint opens it within a second")
    _G.apSystemUnlocked, _G.apSeedLoaded = unlocked, loaded
    apShopForgetSeed()
end)

test("New Crew Member with the crew full: the player is told once and the dashboard counts it", function()
    sim.startRun(true)
    apNotifyResetForTesting()
    local full = sim.player.IsCrewFull
    sim.player.IsCrewFull = function() return true end
    apQueueItem({ kind = "filler", res = "crew", n = 1 })
    sim.jumpArrive()
    sim.tick(2)
    local function told()
        local count = 0
        for _, toast in ipairs(apToastsForTesting()) do
            if toast.text == apT("crew.waiting.new") then count = count + 1 end
        end
        return count
    end
    equals(told(), 1, "the player is told")
    apNotifyResetForTesting()
    sim.jumpArrive()
    sim.tick(2)
    equals(apOwedCrewCount(), 1, "it waits in the count")
    equals(told(), 0, "and it is not said again once the message has gone")
    sim.player.IsCrewFull = full
    sim.jumpArrive()
    sim.tick(2)
    equals(apOwedCrewCount(), 0, "and it boards once there is room")
end)

-- The crew link: crew named after a player send their death to that player only.
local CREW_LINK = {
    { slot = 3, name = "Berserker", death_link = true },
    { slot = 2, name = "Nina", death_link = true },
    { slot = 4, name = "Mika", death_link = false },
}

local function crewLinkRun(trigger, names, crew)
    apCrewNamesConfigure(names or "vanilla", {})
    apDeathLinkConfigure({ enabled = true, trigger = trigger or "crew_link", cloned = false, graceSeconds = 0,
                           crew = CREW_LINK })
    local sent = { to = {}, all = 0, notes = {} }
    local restores = {
        stub("apNetConnected", function() return true end),
        stub("apNetTargetedDeathSupported", function() return true end),
        stub("apNetSendDeathTo", function(slot, cause)
            sent.to[#sent.to + 1] = { slot = slot, cause = cause }
            return true
        end),
        stub("apNetSendDeath", function() sent.all = sent.all + 1 return true end),
        stub("apNotifyStatus", function(text) sent.notes[#sent.notes + 1] = text end),
    }
    sent.restore = function()
        for i = #restores, 1, -1 do restores[i]() end
        apDeathLinkConfigure({ enabled = false, trigger = "both", crew = {} })
    end
    sim.startRun(true)
    local members = {}
    for _, name in ipairs(crew or { "Ash", "Kazu", "Hara", "Lio" }) do
        members[#members + 1] = sim.makeCrew(name, "human", 0)
    end
    sim.player.vCrewList = sim.vector(members)
    sim.tick(60)
    return sent
end

local function crewNamed(name)
    for i = 0, sim.player.vCrewList:size() - 1 do
        if sim.player.vCrewList[i]:GetName() == name then return sim.player.vCrewList[i], i end
    end
end

local function dies(member)
    member.health.first = 0
    sim.tick(30)
    member.bDead = true
    sim.tick(30)
    for i, other in ipairs(sim.player.vCrewList._store) do
        if other == member then table.remove(sim.player.vCrewList._store, i) break end
    end
    sim.tick(60)
end

test("crew link: only players with Death Link get a crew member, even with vanilla names", function()
    local sent = crewLinkRun("crew_link", "vanilla")
    equals(sim.player.vCrewList[0]:GetName(), "Berserker", "the first player")
    equals(sim.player.vCrewList[1]:GetName(), "Nina", "the second")
    equals(sim.player.vCrewList[2]:GetName(), "Hara", "Mika has no Death Link: nobody stands for her")
    equals(sim.player.vCrewList[3]:GetName(), "Lio", "FTL's names for the rest")
    equals(table.concat(apCrewLinkAboard(), ","), "Berserker,Nina", "the dashboard lists them")
    sent.restore()
end)

test("crew link: a crew member named after a player sends the death to that player only", function()
    local sent = crewLinkRun("crew_link")
    dies(crewNamed("Nina"))
    equals(#sent.to, 1, "one death")
    equals(sent.to[1].slot, 2, "for Nina's slot")
    equals(sent.all, 0, "nobody else on DeathLink gets it")
    dies(crewNamed("Lio"))
    equals(#sent.to, 1, "a crew member who stands for no one sends nothing")
    equals(sent.all, 0, "not even to everyone")
    sent.restore()
end)

test("crew link: when a player's crew member dies, a free one takes their name at once", function()
    local sent = crewLinkRun("crew_link")
    dies(crewNamed("Nina"))
    local hara = sim.player.vCrewList[1]
    equals(hara:GetName(), "Nina", "Hara stood for no one: she is Nina now")
    check(sent.notes[#sent.notes]:find("Hara", 1, true) ~= nil, "and the player is told who took the place")
    equals(crewNamed("Lio") ~= nil, true, "one replacement only, never two for the same player")
    sim.tick(600)
    dies(hara)
    equals(#sent.to, 2, "the new Nina sends hers to Nina too")
    equals(sent.to[2].slot, 2, "same slot")
    equals(crewNamed("Nina"), sim.player.vCrewList[1], "Lio takes over in turn")
    sent.restore()
end)

test("crew link: a renamed crew member stands for no one, and a free one takes the player", function()
    local sent = crewLinkRun("crew_link")
    local member = crewNamed("Berserker")
    member:SetName({ data = "Bob" })
    sim.tick(60)
    equals(member:GetName(), "Bob", "the name the player chose stays")
    check(crewNamed("Berserker") ~= nil, "Berserker went to a free crew member")
    dies(member)
    equals(#sent.to, 0, "Bob's death goes nowhere")
    sent.restore()
end)

test("crew link: a continued run shows long names cut short, the link stays with the same crew member", function()
    local sent = crewLinkRun("crew_link")
    local berserker = crewNamed("Berserker")
    -- What FTL does when it loads the saved run: the short name for show, the whole one kept aside.
    for i = 0, sim.player.vCrewList:size() - 1 do
        local member = sim.player.vCrewList[i]
        if #member._name > 8 then member._name = member._name:sub(1, 7) .. "." end
    end
    sim.clearLog()
    sim.tick(120)
    equals(berserker:GetName(), "Berserk.", "FTL shows the short name")
    check(not sim.logged("now stands for"), "the link did not move to someone else")
    local named = 0
    for i = 0, sim.player.vCrewList:size() - 1 do
        if apCrewFullName(sim.player.vCrewList[i]) == "Berserker" then named = named + 1 end
    end
    equals(named, 1, "one Berserker aboard, never two")
    dies(berserker)
    equals(#sent.to, 1, "the death still goes")
    equals(sent.to[1].slot, 3, "to Berserker")
    sent.restore()
end)

test("crew link: a crew member FTL named like a player is not linked", function()
    local sent = crewLinkRun("crew_link")
    local lookalike = crewNamed("Lio")
    lookalike:SetName({ data = "Nina" })
    dies(crewNamed("Nina"))
    sent.to = {}
    dies(lookalike)
    equals(#sent.to, 0, "the lookalike was never given the name by the mod")
    sent.restore()
end)

test("crew link: with nobody free, a dead player's name waits for the next recruit", function()
    local sent = crewLinkRun("crew_link", "vanilla", { "Ash", "Kazu" })
    local nina = crewNamed("Nina")
    dies(nina)
    equals(crewNamed("Nina"), nil, "nobody free: no Nina for now")
    sim.cloneQueue = { nina }
    local recruit = sim.player:AddCrewMemberFromString("Lio", "rock", false, 0, false, false)
    sim.tick(30)
    sim.cloneQueue = nil
    equals(recruit:GetName(), "Nina", "the recruit: the game keeps her body in its clone list, no Clone Bay")
    sim.tick(600)
    dies(recruit)
    equals(#sent.to, 2, "the new Nina is linked too")
    equals(sent.to[2].slot, 2, "to the same slot")
    sent.restore()
end)

test("crew link: a continued run keeps who stands for whom", function()
    local sent = crewLinkRun("crew_link")
    local saved = sim.player.vCrewList
    sim.startRun(false)
    sim.player.vCrewList = saved
    sim.tick(60)
    dies(crewNamed("Berserker"))
    equals(#sent.to, 1, "the link was kept with the run")
    equals(sent.to[1].slot, 3, "Berserker's slot")
    sent.restore()
end)

test("crew link both: a crew death waits a moment, then goes to its player", function()
    local sent = crewLinkRun("crew_link_both")
    dies(crewNamed("Nina"))
    equals(#sent.to, 0, "held in case the run is lost")
    sim.tick(300)
    equals(#sent.to, 1, "then sent")
    equals(sent.to[1].slot, 2, "to Nina")
    equals(sent.all, 0, "the run goes on: nothing for everyone")
    sent.restore()
end)

test("crew link both: the last death sends one death to everyone and none to its player", function()
    local sent = crewLinkRun("crew_link_both")
    dies(crewNamed("Nina"))
    apDeathLinkOnRunEnd("crew", "no living crew left")
    sim.tick(400)
    equals(#sent.to, 0, "the held death was dropped")
    equals(sent.all, 1, "one death for everyone")
    sent.restore()
end)

test("crew link: a destroyed ship sends each linked crew member's death to their player, nothing for everyone", function()
    local sent = crewLinkRun("crew_link")
    apDeathLinkOnRunEnd("destroyed", "hull destroyed")
    equals(sent.all, 0, "crew_link only follows the crew")
    equals(#sent.to, 2, "Berserker and Nina were aboard")
    sim.tick(120)
    equals(#sent.to, 2, "and nobody is counted twice afterwards")
    sent.restore()
end)

test("crew link: the whole crew dying at once, the last deaths at the end screen still go, a taken-over link too", function()
    local sent = crewLinkRun("crew_link")
    dies(crewNamed("Nina"))
    equals(sent.to[1].slot, 2, "Nina's death goes to Nina")
    local heir = crewNamed("Nina")
    check(heir ~= nil, "a free crew member took Nina's place")
    sim.tick(60 * 11)
    -- Everyone falls at once: the end screen comes before the crew check sees them dead.
    for i = 0, sim.player.vCrewList:size() - 1 do sim.player.vCrewList[i].health.first = 0 end
    apDeathLinkOnRunEnd("crew", "no living crew left")
    local slots = {}
    for _, entry in ipairs(sent.to) do slots[#slots + 1] = entry.slot end
    table.sort(slots)
    equals(table.concat(slots, ","), "2,2,3", "Berserker's, and the new Nina's: each once")
    equals(sent.all, 0, "nothing for everyone")
    sim.tick(120)
    equals(#sent.to, 3, "nothing more afterwards")
    sent.restore()
end)

test("crew link: a server older than 0.6.8 gets no death at all and the player is told", function()
    local sent = crewLinkRun("crew_link")
    local alerts = {}
    local restoreAlert = stub("apNotifyAlert", function(text) alerts[#alerts + 1] = text end)
    local restoreOld = stub("apNetTargetedDeathSupported", function() return false end)
    sim.tick(30)
    dies(crewNamed("Nina"))
    restoreOld()
    restoreAlert()
    equals(#sent.to, 0, "a targeted death would reach everyone on such a server")
    equals(sent.all, 0, "and nothing goes to everyone instead")
    equals(#alerts, 1, "told once")
    check(apDeathLinkOldServer(), "the dashboard says it too")
    sent.restore()
end)

test("crew link: the crew box of a linked crew member gets the Archipelago badge", function()
    local sent = crewLinkRun("crew_link")
    local nina = crewNamed("Nina")
    local hara = crewNamed("Hara")
    sim.crewBoxes = string.format("%d 10 60 90 30;%d 10 100 90 30;", nina.extend.selfId, hara.extend.selfId)
    local boxes = apNetCrewBoxes()
    equals(#boxes, 2, "both boxes read")
    equals(boxes[1].y, 60, "with their place")
    sim.images = {}
    sim.renderGui()
    local badges = {}
    for _, image in ipairs(sim.images) do
        if tostring(image.texture.name):find("weapbox_icon_W_ap", 1, true) then badges[#badges + 1] = image end
    end
    sim.crewBoxes = nil
    sent.restore()
    equals(#badges, 1, "one badge: Hara stands for no one")
    check(badges[1].y >= 60 and badges[1].y + badges[1].h <= 90, "on Nina's box")
    check(badges[1].x >= 10 and badges[1].x + badges[1].w <= 100, "inside it")
end)

test("crew link: each linked crew member has their player's colour, on the crew box and under their feet", function()
    local sent = crewLinkRun("crew_link")
    local berserker, nina, hara = crewNamed("Berserker"), crewNamed("Nina"), crewNamed("Hara")
    for _, member in ipairs({ berserker, nina, hara }) do member.x, member.y = 100, 200 end
    nina.x, nina.y = 150, 250
    sim.crewBoxes = string.format("%d 10 60 90 30;%d 10 100 90 30;%d 10 140 90 30;", berserker.extend.selfId,
                                  nina.extend.selfId, hara.extend.selfId)
    sim.renderGui()
    local outlines = sim.outlines
    sim.renderShipFloor(0)
    local circles = sim.circles
    nina.currentShipId = 1
    sim.renderShipFloor(1)
    local boarding = sim.circles
    sim.crewBoxes = nil
    sent.restore()
    equals(#outlines, 2, "two boxes framed: Hara stands for no one")
    check(outlines[1].color.r ~= outlines[2].color.r or outlines[1].color.b ~= outlines[2].color.b,
          "in two different colours")
    equals(#circles, 2, "a disc under each of them in the ship")
    equals(circles[2].x, 150, "under Nina")
    equals(circles[2].color.b, outlines[2].color.b, "in Nina's colour")
    check(circles[2].color.a < 1, "see-through, the crew member stays visible")
    equals(#boarding, 1, "Nina boarding the enemy ship keeps hers there")
end)
