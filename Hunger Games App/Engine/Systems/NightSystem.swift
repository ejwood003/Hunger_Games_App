import Foundation

extension NightAction {
    var title: String {
        switch self {
        case .sleep: "Sleep"
        case .watch: "Keep watch"
        case .craftSnare: "Craft a snare"
        case .craftShelter: "Build a shelter"
        case .craftSpear: "Carve a spear"
        case .forage: "Forage in the dark"
        }
    }

    var detail: String {
        switch self {
        case .sleep: "Heal well, but risk an ambush"
        case .watch: "Stay safe, heal little"
        case .craftSnare: "Craftsmanship + Snares · food at dawn"
        case .craftShelter: "Craftsmanship · warmth, cover, rest"
        case .craftSpear: "Craftsmanship · an improvised weapon"
        case .forage: "Survival, at a penalty"
        }
    }
}

extension GameEngine {
    func startNight(_ state: inout GameState) {
        if state.pursuit != nil {
            let plural = state.pursuit!.isMutts || state.pursuit!.tributeIDs.count > 1
            state.addLog("Darkness swallows the trail. \(pursuerNames(state)) \(plural ? "lose" : "loses") you in the night.", .success)
            state.pursuit = nil
        }
        state.hunters = [:]
        let fallen = state.fallenToday.compactMap { state.tribute($0) }
        state.signals.append(.anthem)
        if fallen.isEmpty {
            state.addLog("Night falls. The anthem plays over an empty sky. No one died today.", .system)
        } else {
            let faces = fallen.map { "\($0.name), District \($0.district)" }.joined(separator: "; ")
            state.addLog("Night falls. The anthem plays, and the fallen appear in the sky: \(faces).", .cannon)
        }
        let (gift, note) = sponsorGift(&state)
        state.phase = .night(NightState(fallen: fallen.map(\.name), gift: gift, note: note))
    }

    func nightOptions(_ state: GameState) -> [ChoiceOption] {
        NightAction.allCases
            .filter { !(state.arena == .games50 && $0 == .forage) }
            .map { ChoiceOption(title: $0.title, detail: $0.detail, action: .night($0)) }
    }

    func resolveNight(_ action: NightAction, _ state: inout GameState) {
        guard case .night = state.phase else { return }
        let stats = state.player.tribute.stats
        var ambushChance = 0.0

        switch action {
        case .sleep:
            let amount = 10 + stats[.endurance] + (state.shelterTonight ? 5 : 0)
            healPlayer(amount, &state)
            state.addLog("You sleep fitfully. (+\(amount) health)")
            ambushChance = 0.22 - Double(effectiveStat(.stealth, state)) * 0.015 - Double(state.allies.count) * 0.05
        case .watch:
            let amount = state.allies.isEmpty ? 4 : 10
            healPlayer(amount, &state)
            state.addLog(state.allies.isEmpty
                ? "You keep watch through the long dark, dozing only in snatches. (+\(amount) health)"
                : "You and your allies take shifts on watch. (+\(amount) health)")
            ambushChance = 0.03
        case .craftSnare:
            if roll(Check(stat: .craftsmanship, skill: .snares, difficulty: 10), &state).success {
                state.snareSet = true
                state.addLog("You set a careful snare along a game trail.", .success)
            } else {
                state.addLog("Your snare falls apart in clumsy fingers.")
            }
            ambushChance = 0.1
        case .craftShelter:
            if roll(Check(stat: .craftsmanship, difficulty: 9), &state).success {
                state.shelterTonight = true
                let amount = 8 + stats[.endurance] / 2
                healPlayer(amount, &state)
                state.addLog("You weave a low shelter of branches and sleep hidden inside it. (+\(amount) health)", .success)
            } else {
                state.addLog("Your shelter collapses twice. You give up and curl in the open.")
            }
            ambushChance = 0.08
        case .craftSpear:
            if roll(Check(stat: .craftsmanship, difficulty: 10), &state).success {
                state.addLog("You whittle a straight branch to a wicked point.", .success)
                grantItem("improvised_spear", &state)
            } else {
                state.addLog("The wood splits. Nothing to show for the night but blisters.")
            }
            ambushChance = 0.1
        case .forage:
            if state.arena == .games50 {
                state.addLog("In the dark, every leaf could be the one that kills you. You stay put.")
            } else if roll(Check(stat: .survival, difficulty: 12), &state).success {
                let find = state.rng.pick(["roots", "berries", "groosling_egg", "water_flask"]) ?? "roots"
                state.addLog("Feeling your way through the dark, you find something.", .success)
                grantItem(find, &state)
            } else {
                state.addLog("You stumble around in the dark and come back with nothing but scratches.")
                damagePlayer(3, cause: "the dark", &state)
            }
            ambushChance = 0.18
        }

        applyCold(&state)
        let traitor = updateAllyTrust(&state)
        dawn(&state)

        if let traitor {
            startCombat(enemyTributes: [traitor], enemyFirstStrike: true, &state)
            return
        }
        ambushChance *= state.config.difficulty.encounterMultiplier
        if state.player.tribute.health > 0, state.rng.chance(max(0.02, ambushChance)) {
            let hostiles = state.livingNPCs.filter { !$0.isAlly && !isFriendlyToPlayer($0, state) }
            let near = hostiles.min { $0.position.distance(to: state.player.tribute.position) < $1.position.distance(to: state.player.tribute.position) }
            if let near, let index = state.index(of: near.id) {
                state.tributes[index].position = state.player.tribute.position
                state.tributes[index].metPlayer = true
                state.addLog("You wake to the scrape of a boot. \(near.name) of District \(near.district) is standing over you!", .danger)
                startCombat(enemyTributes: [near.id], enemyFirstStrike: true, &state)
            }
        }
    }

    func applyCold(_ state: inout GameState) {
        let warmth = clothingTotal(\.warmth, state)
            + (hasItem(tagged: "bedroll", state) ? 3 : 0)
            + (state.shelterTonight ? 3 : 0)
        let freezing = state.flags.remove("freezingNight") != nil ? 4 : 0
        let shortfall = arena(state).nightCold + freezing - warmth
        guard shortfall > 0 else { return }
        damagePlayer(shortfall * 3, cause: "the cold", &state)
        state.addLog("The cold sinks into your bones. (−\(shortfall * 3) health)", .danger)
    }

    func dawn(_ state: inout GameState) {
        state.day += 1
        state.turn = 0
        state.fallenToday = []
        state.shelterTonight = false
        state.phase = .exploring
        addFavor(state.player.tribute.stats[.charisma] / 2, &state)
        state.addLog("Day \(state.day) dawns over the arena. \(state.aliveCount) tributes remain.", .system)
        if state.snareSet {
            state.snareSet = false
            if state.rng.chance(0.7) {
                state.addLog("Your snare caught something in the night.", .success)
                grantItem("cooked_rabbit", &state)
            } else {
                state.addLog("Your snare is empty, sprung by something clever.")
            }
        }
        raiseLava(&state)
        if state.day > GameState.dayCap && !state.flags.contains("suddenDeath") {
            state.flags.insert("suddenDeath")
            state.herding = true
            state.addLog("Claudius Templesmith's voice booms: the Gamemakers have lost their patience. Every tribute will be driven together. The Games end now.", .system)
        }
    }
}

// MARK: - Sponsors

extension GameEngine {
    func mentorName(_ state: GameState) -> String {
        state.mentor ?? state.mentorOptions.first ?? "Your mentor"
    }

    /// The perk of the mentor the player chose on the train. Skipping the reaping means no perk.
    func mentorPerk(_ state: GameState) -> MentorPerk? {
        state.mentor.flatMap { content.mentor($0)?.perk }
    }

    /// Chance of a parachute each night, weighted by favor and aimed at your biggest need.
    func sponsorGift(_ state: inout GameState) -> (String?, String?) {
        let favor = state.player.sponsorFavor
        let often = mentorPerk(state)?.gifts == "often"
        let threshold = often ? 20 : 30
        guard favor >= threshold, state.rng.chance(Double(favor) / (often ? 100 : 130)) else { return (nil, nil) }
        let player = state.player
        let medicineFirst = mentorPerk(state)?.gifts == "medicine"
        let giftID: String
        let note: String
        if state.arena == .games75 && !hasItem(tagged: "spile", state) && player.thirst < 60 {
            giftID = "spile"
            note = "\"Drink from the trees.\""
        } else if state.arena == .games50 && !hasItem(tagged: "charcoal", state) {
            giftID = "charcoal"
            note = "\"Don't trust anything pretty.\""
        } else if player.tribute.health < player.tribute.maxHealth / 2
                    || (medicineFirst && player.tribute.health < player.tribute.maxHealth * 3 / 4) {
            giftID = favor >= 60 ? "medkit" : "bandages"
            note = "\"Stay alive. Everyone's watching.\""
        } else if player.thirst < 40 {
            giftID = "water_flask"
            note = "\"You're thirsty. Fix it.\""
        } else if player.hunger < 40 {
            giftID = "bread"
            note = "\"Eat something. You look terrible.\""
        } else if equippedWeapon(state) == nil, let skill = player.tribute.proficiencies.bestWeaponSkill,
                  let weapon = content.signatureWeapon(for: skill) {
            giftID = weapon
            note = "\"You know what to do with this.\""
        } else {
            giftID = "dried_beef"
            note = "\"Keep giving them a show.\""
        }
        guard let def = content.item(giftID) else { return (nil, nil) }
        addFavor(-30, &state)
        state.signals.append(.parachute)
        let fullNote = "\(note) — \(mentorName(state))"
        state.addLog("A silver parachute drifts down out of the dark. Inside: \(def.name). \(fullNote)", .sponsor)
        grantItem(giftID, &state)
        return (def.name, fullNote)
    }
}
