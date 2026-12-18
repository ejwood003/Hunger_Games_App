import Foundation

/// Reaping mode: the chapters between your name being called and your plate rising into the arena.
extension PreludeStage {
    var title: String {
        switch self {
        case .reaping: "The Reaping"
        case .train: "The Train to the Capitol"
        case .training(let day): "Training: Day \(day)"
        case .privateSession: "Private Session"
        case .interview: "The Interview"
        case .launch: "The Launch Room"
        }
    }
}

private enum TrainingStation: Int, CaseIterable {
    case weapons, snares, plants, camouflage, climbing, watchCareers

    var stat: StatKind? {
        switch self {
        case .weapons: nil
        case .snares: .craftsmanship
        case .plants: .survival
        case .camouflage: .stealth
        case .climbing: .agility
        case .watchCareers: .perception
        }
    }

    var flag: String { "station-\(rawValue)" }
}

private enum SessionShowcase: Int, CaseIterable {
    case weapon, agility, clever, survival

    var title: String {
        switch self {
        case .weapon: "Plan to show off with your weapon"
        case .agility: "Plan an obstacle-course run"
        case .clever: "Plan something they won't expect"
        case .survival: "Plan to show your survival skills"
        }
    }

    var stat: StatKind {
        switch self {
        case .weapon: .strength
        case .agility: .agility
        case .clever: .intelligence
        case .survival: .survival
        }
    }
}

extension GameEngine {
    static let drillsForTier = 2

    func districtPartner(_ state: GameState) -> Tribute? {
        let player = state.player.tribute
        return state.tributes.first { $0.district == player.district && $0.gender != player.gender && $0.isAlive }
    }

    // MARK: - Entering chapters

    func enterPrelude(_ stage: PreludeStage, _ state: inout GameState) {
        state.phase = .prelude(stage)
        let player = state.player.tribute
        switch stage {
        case .reaping:
            if state.arena == .games75 {
                state.addLog("The Third Quarter Quell: this year's tributes will be reaped from the existing pool of victors. The escort's hand closes on a slip of paper, and it's your name. Again.", .system)
            } else if player.isCareer {
                state.addLog("Reaping Day in District \(player.district). The escort calls a name, a scared kid who never trained a day. Before they reach the steps, you're already moving. This is what you trained for.", .system)
            } else {
                let count = state.arena == .games50 ? "two boys and two girls" : "one boy and one girl"
                state.addLog("Reaping Day in District \(player.district). The square is silent as the escort reaches into the glass ball. This year it's \(count). The slip unfolds, and the name is yours: \(player.name).", .system)
            }
        case .train:
            state.addLog("The train to the Capitol is all velvet and silver and more food than you've seen in your life. Your mentor, \(mentorName(state)), slumps into the seat across from you. \"So. You want to live?\"")
        case .training(let day):
            if day == 1 {
                state.addLog("The Training Center. Stations line the gym: weapons, knots, edible plants, camouflage, climbing. The Careers are already throwing spears.")
            } else if day == 3 {
                state.addLog("The last day of training. Tomorrow you face the Gamemakers alone. Time to decide how you'll impress them.")
            } else {
                state.addLog("Another day in the Training Center.")
            }
        case .privateSession:
            state.addLog("Your name is called. You walk into the gym alone. The Gamemakers lounge on a balcony above, half of them already bored, a roast pig on the table between them.")
        case .interview:
            let score = state.trainingScore.map { "Your training score of \($0) is still the talk of the Capitol. " } ?? ""
            state.addLog("\(score)The night of the interviews. Caesar Flickerman's teeth gleam under the lights as he beckons you out. \"Welcome! Tell us about yourself.\"")
        case .launch:
            state.addLog("The launch room, deep under the arena. Your stylist zips your jacket and squeezes your hand. A voice says, \"Twenty seconds.\" You step into the glass tube.")
        }
    }

    // MARK: - Options

    func preludeOptions(_ stage: PreludeStage, _ state: GameState) -> [ChoiceOption] {
        let player = state.player.tribute
        switch stage {
        case .reaping:
            if player.isCareer && state.arena != .games75 {
                return [
                    ChoiceOption(title: "\"I volunteer as tribute!\"", detail: "Charisma · win the crowd", action: .prelude(0)),
                    ChoiceOption(title: "Step forward coolly", detail: "Quiet confidence", action: .prelude(1)),
                ]
            }
            return [
                ChoiceOption(title: "Walk to the stage, chin up", detail: "Willpower · show no fear", action: .prelude(0)),
                ChoiceOption(title: "Let them see you're shaken", detail: "A little sympathy", action: .prelude(1)),
            ]
        case .train:
            var options = [
                ChoiceOption(title: "Ask how to survive the arena", detail: "Start the Games knowing more of the map", action: .prelude(0)),
                ChoiceOption(title: "Ask how to win sponsors", detail: "Sponsor favor", action: .prelude(1)),
            ]
            if let partner = districtPartner(state) {
                options.append(ChoiceOption(title: "Get to know \(partner.name)", detail: "Your district partner", action: .prelude(2)))
            }
            return options
        case .training(let day):
            if day == 3 {
                return SessionShowcase.allCases.map {
                    ChoiceOption(title: $0.title, detail: $0.stat.displayName, action: .prelude($0.rawValue))
                }
            }
            return TrainingStation.allCases.map { station in
                let used = station != .weapons && state.flags.contains(station.flag)
                return ChoiceOption(title: stationTitle(station, state), detail: stationDetail(station, state),
                                    enabled: !used, action: .prelude(station.rawValue))
            }
        case .privateSession:
            return [
                ChoiceOption(title: "Do what you planned, cleanly", detail: "Your showcase", action: .prelude(0)),
                ChoiceOption(title: "Do something they won't forget", detail: "Charisma · big risk, big reward", action: .prelude(1)),
            ]
        case .interview:
            var options = [
                ChoiceOption(title: "Humble", detail: "Charisma · easy", action: .prelude(0)),
                ChoiceOption(title: "Cocky", detail: "Charisma · hard, big payoff", action: .prelude(1)),
                ChoiceOption(title: "Mysterious", detail: "Charisma", action: .prelude(2)),
            ]
            if let partner = districtPartner(state) {
                options.append(ChoiceOption(title: "Star-crossed", detail: "Charisma · confess your love for \(partner.name)", action: .prelude(3)))
            }
            return options
        case .launch:
            return [ChoiceOption(title: "Rise into the arena", action: .prelude(0))]
        }
    }

    private func stationTitle(_ station: TrainingStation, _ state: GameState) -> String {
        switch station {
        case .weapons:
            let skill = state.player.tribute.proficiencies.bestWeaponSkill ?? .knife
            return "Drill with the \(skill.displayName.lowercased())"
        case .snares: return "Knots and snares"
        case .plants: return "Edible plants"
        case .camouflage: return "Camouflage"
        case .climbing: return "Climbing and ropes"
        case .watchCareers: return "Watch the Careers"
        }
    }

    private func stationDetail(_ station: TrainingStation, _ state: GameState) -> String {
        guard let stat = station.stat else {
            let drills = state.flags.filter { $0.hasPrefix("drill-") }.count
            return drills == 0 ? "Two days of drills: weapon skill up" : "One more day: weapon skill up"
        }
        return "+1 \(stat.displayName)"
    }

    // MARK: - Resolution

    func resolvePrelude(_ index: Int, _ state: inout GameState) {
        guard case .prelude(let stage) = state.phase else { return }
        let player = state.player.tribute
        switch stage {
        case .reaping:
            if player.isCareer && state.arena != .games75 {
                if index == 0 && roll(Check(stat: .charisma, difficulty: 9), &state).success {
                    addFavor(4, &state)
                    state.addLog("Your voice rings across the square. The cameras love you already.", .success)
                } else {
                    addFavor(2, &state)
                    state.addLog("You take the stage like you own it.")
                }
            } else if index == 0 {
                if roll(Check(stat: .willpower, difficulty: 9), &state).success {
                    addFavor(3, &state)
                    state.addLog("You walk up the steps without a tremor. Somewhere in the Capitol, someone takes note.", .success)
                } else {
                    state.addLog("Your knees nearly give out on the steps, but you make it.")
                }
            } else {
                addFavor(2, &state)
                state.addLog("Your face crumples on every screen in Panem. A few soft hearts in the Capitol break for you.")
            }
            enterPrelude(.train, &state)

        case .train:
            switch index {
            case 0:
                state.flags.insert("mentorAdvice")
                state.addLog("\"Find water. Don't go for the Cornucopia unless you can win the fight there.\" \(mentorName(state)) sketches what they know of past arenas on a napkin.", .success)
            case 1:
                addFavor(6, &state)
                state.addLog("\"Give them a reason to like you, and they'll keep you alive.\" \(mentorName(state)) promises to work the sponsors.", .success)
            default:
                if let partner = districtPartner(state), let i = state.index(of: partner.id) {
                    state.tributes[i].trust += 30
                    state.tributes[i].metPlayer = true
                    state.addLog("You and \(partner.name) talk late into the night as the countryside rushes past. Whatever happens, you won't be strangers in there.", .success)
                }
            }
            enterPrelude(.training(day: 1), &state)

        case .training(let day):
            if day == 3 {
                let showcase = SessionShowcase(rawValue: index) ?? .weapon
                state.flags.insert("showcase-\(showcase.rawValue)")
                state.addLog("You spend the day rehearsing for the Gamemakers.")
                enterPrelude(.privateSession, &state)
                return
            }
            let station = TrainingStation(rawValue: index) ?? .weapons
            if let stat = station.stat {
                state.flags.insert(station.flag)
                state.player.tribute.stats[stat] += 1
                state.addLog("You spend the day at the \(stationTitle(station, state).lowercased()) station. (+1 \(stat.displayName))", .success)
                if station == .watchCareers, let career = state.tributes.first(where: { $0.isCareer && $0.district != player.district }) {
                    state.addLog("You learn a lot watching \(career.name) of District \(career.district). Mostly that you don't want to meet them in there.")
                }
            } else {
                state.flags.insert("drill-\(day)")
                let skill = player.proficiencies.bestWeaponSkill ?? .knife
                let drills = state.flags.filter { $0.hasPrefix("drill-") }.count
                if drills >= GameEngine.drillsForTier {
                    let current = player.proficiencies.tier(skill)
                    let next: ProficiencyTier = current == .untrained ? .trained : .expert
                    state.player.tribute.proficiencies[skill] = next
                    state.addLog("A second day of drills, and it clicks. Your \(skill.displayName.lowercased()) work is sharper than ever. (\(skill.displayName): \(next.rawValue.capitalized))", .success)
                } else {
                    state.addLog("You drill with the \(skill.displayName.lowercased()) until your arms ache. One more day and it'll stick.")
                }
            }
            state.player.tribute.maxHealth = Tribute.maxHealth(for: state.player.tribute.stats, isPlayer: true)
            state.player.tribute.health = state.player.tribute.maxHealth
            enterPrelude(.training(day: day + 1), &state)

        case .privateSession:
            let showcase = SessionShowcase.allCases.first { state.flags.contains("showcase-\($0.rawValue)") } ?? .weapon
            var total = state.rng.d10() + effectiveStat(showcase.stat, state)
            if showcase == .weapon, let skill = player.proficiencies.bestWeaponSkill {
                total += player.proficiencies.tier(skill).checkBonus
            }
            if index == 1 {
                if roll(Check(stat: .charisma, difficulty: 12), &state).success {
                    total += 4
                    state.addLog("You finish, then turn and put an arrow, a knife, a word, right where they'll never forget it. The balcony goes silent.", .success)
                } else {
                    total -= 4
                    state.addLog("Your stunt falls flat. Someone on the balcony laughs.", .danger)
                }
            } else {
                state.addLog("You do exactly what you planned, and you do it well.")
            }
            let score = min(12, max(1, Int((Double(total) / 1.6).rounded()) + (player.isCareer ? 1 : 0)))
            state.trainingScore = score
            addFavor(score * 2, &state)
            state.addLog("That night, Caesar Flickerman reads the training scores. \(player.name), District \(player.district): \(score).", score >= 9 ? .success : .system)
            if score >= 9 && !player.isCareer {
                state.addLog("Across the room, the Careers are staring at you. You've made yourself a target.", .danger)
            }
            enterPrelude(.interview, &state)

        case .interview:
            switch index {
            case 0:
                if roll(Check(stat: .charisma, difficulty: 8), &state).success {
                    addFavor(4, &state)
                    state.addLog("You talk about home and the people you love. The audience sighs.", .success)
                } else {
                    state.addLog("You mumble through it. Caesar does his best to rescue you.")
                }
            case 1:
                if roll(Check(stat: .charisma, difficulty: 11), &state).success {
                    addFavor(10, &state)
                    state.addLog("\"I'm going to win.\" You say it like a fact, and the crowd roars.", .success)
                } else {
                    addFavor(-3, &state)
                    state.addLog("Your bravado comes off as nerves. A few people boo.", .danger)
                }
            case 2:
                if roll(Check(stat: .charisma, difficulty: 10), &state).success {
                    addFavor(6, &state)
                    state.addLog("You give them almost nothing, and they lean in for more.", .success)
                } else {
                    state.addLog("Mysterious turns out to look a lot like dull.")
                }
            default:
                let partner = districtPartner(state)
                if roll(Check(stat: .charisma, difficulty: 10), &state).success {
                    addFavor(12, &state)
                    if let partner, let i = state.index(of: partner.id) { state.tributes[i].trust += 20 }
                    state.addLog("\"It wouldn't matter if I won. Because \(partner?.name ?? "they") came here with me.\" The Capitol loses its mind.", .success)
                } else {
                    addFavor(2, &state)
                    state.addLog("The confession comes out awkward. The audience isn't sure what to make of it.")
                }
            }
            enterPrelude(.launch, &state)

        case .launch:
            beginBloodbath(&state)
        }
    }

    /// Ends the prelude and raises the plate.
    func beginBloodbath(_ state: inout GameState) {
        state.day = 1
        state.turn = 0
        state.phase = .bloodbath
        let arena = arena(state)
        if state.flags.contains("mentorAdvice") {
            revealAround(state.player.tribute.position, radius: 2, &state)
        }
        state.addLog("\(state.title). \(arena.name).", .system)
        state.addLog(arena.summary)
        state.addLog("Your metal plate rises into blinding daylight. \(state.tributes.count) tributes stand in a ring around the Cornucopia. Sixty seconds on the clock...")
    }
}
