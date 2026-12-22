import Foundation

/// Reaping mode: the chapters between your name being called and your plate rising into the arena.
extension PreludeStage {
    var title: String {
        switch self {
        case .reaping: "The Reaping"
        case .mentor: "Your Mentor"
        case .train: "The Train to the Capitol"
        case .allianceTutorial: "Allies and Sponsors"
        case .training(let day), .station(let day, _): "Training: Day \(day)"
        case .showcase: "The Night Before"
        case .privateSession: "Private Session"
        case .score: "Training Scores"
        case .interview: "The Interview"
        case .sponsorReveal: "The Sponsors"
        case .launch: "The Launch Room"
        }
    }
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

extension MentorPerk {
    var summary: String {
        if let stat { return "+1 \(stat.displayName)" }
        if let favor { return "+\(favor) sponsor favor" }
        if let weapon { return "\(weapon.displayName) training" }
        switch gifts {
        case "medicine": return "Sends medicine first"
        case "often": return "Sponsor gifts arrive more often"
        default: return "Moral support"
        }
    }
}

extension GameEngine {
    static let trainingDays = 3
    static let dummyID = "training-dummy"
    static let dummyHealth = 30
    static let allianceTutorialSteps = 3
    static let trainingWeapons: [Skill] = [.bow, .spear, .knife, .sword, .axe, .trident, .mace, .blowgun, .sickle]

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
        case .mentor:
            if state.mentorOptions.count > 1 {
                state.addLog("The train to the Capitol is all velvet and silver and more food than you've seen in your life. Two of District \(player.district)'s victors are waiting in the dining car. Only one of them will be in your corner.")
            } else {
                state.addLog("The train to the Capitol is all velvet and silver and more food than you've seen in your life. District \(player.district) has exactly one living victor, and \(mentorName(state)) is already into the second bottle.")
            }
        case .train:
            state.addLog("\(mentorName(state)) slumps into the seat across from you. \"So. You want to live? Then we have a decision to make about how you spend the next few days.\"")
        case .allianceTutorial(let step):
            state.addLog(allianceLesson(step, state))
        case .training(let day):
            if state.training == nil { state.training = TrainingState() }
            state.training?.day = day
            state.training?.position = TrainingState.entrance
            if day == 1 {
                state.addLog("The Training Center: a gym the size of a stadium, a station on every wall. Survival, crafting, weapons, edible plants, camouflage, climbing. The Careers are already throwing spears.")
            } else if day == Self.trainingDays {
                state.addLog("The last day of training. Tomorrow you face the Gamemakers alone.")
            } else {
                state.addLog("Day \(day) in the Training Center.")
            }
            if let path = state.training?.path {
                state.addLog(path == .mentor
                    ? "\(mentorName(state)) wants you at the \(TrainingStation.mentorPlan(day: day).title) station today. It's lit up across the gym."
                    : "Pick any station you haven't worked yet.", .system)
            }
        case .station(_, let station):
            state.addLog(stationLesson(station, state))
        case .showcase:
            state.addLog("Tomorrow you face the Gamemakers alone. \(mentorName(state)) leans back. \"Fifteen minutes. What are you going to show them?\"")
        case .privateSession:
            state.addLog("Your name is called. You walk into the gym alone. The Gamemakers lounge on a balcony above, half of them already bored, a roast pig on the table between them.")
        case .score:
            break
        case .interview:
            let score = state.trainingScore.map { "Your training score of \($0) is still the talk of the Capitol. " } ?? ""
            state.addLog("\(score)The night of the interviews. Caesar Flickerman's teeth gleam under the lights as he beckons you out. \"Welcome! Tell us about yourself.\"")
        case .sponsorReveal(let before, let after):
            let change = after - before
            state.addLog(change >= 0
                ? "The sponsors' board updates overnight. Your number climbs. (+\(change) sponsor favor)"
                : "The sponsors' board updates overnight. Your number slips. (\(change) sponsor favor)", change >= 0 ? .success : .danger)
        case .launch:
            state.training = nil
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
        case .mentor:
            return state.mentorOptions.enumerated().map { index, name in
                let def = content.mentor(name)
                let detail = [def?.victory, def?.perk.summary].compactMap { $0 }.joined(separator: " · ")
                return ChoiceOption(title: state.mentorOptions.count > 1 ? "Choose \(name)" : "Sit down with \(name)",
                                    detail: detail, action: .prelude(index))
            }
        case .train:
            return [
                ChoiceOption(title: "Learn about alliances and sponsorships", detail: "A lesson with your district partner", action: .prelude(0)),
                ChoiceOption(title: "Go at it alone", detail: "Study maps of past arenas instead", action: .prelude(1)),
            ]
        case .allianceTutorial(let step):
            let partner = districtPartner(state)?.name ?? "your district partner"
            let title = switch step {
            case 0: "Offer \(partner) an alliance"
            case 1: "Share your dinner with \(partner)"
            default: "Wave to the cameras on the platform"
            }
            let detail = switch step {
            case 0: "Trust"
            case 1: "Trust · a gift builds loyalty"
            default: "Sponsor favor"
            }
            return [ChoiceOption(title: title, detail: detail, action: .prelude(0))]
        case .training(let day):
            guard let training = state.training, training.path != nil else {
                return [
                    ChoiceOption(title: "Follow your mentor's suggestions", detail: "Survival, Crafting, then Weapons", action: .prelude(0)),
                    ChoiceOption(title: "Go it your own way", detail: "Pick any station each day", action: .prelude(1)),
                ]
            }
            var options: [ChoiceOption] = []
            if let station = TrainingStation.at(training.position) {
                options.append(ChoiceOption(title: "Train here", detail: station.title,
                                            enabled: isStationOpen(station, day: day, state), action: .prelude(0)))
            }
            for direction in Direction.allCases where TrainingState.contains(training.position.moved(direction)) {
                options.append(ChoiceOption(title: "Walk \(direction.rawValue)", action: .move(direction)))
            }
            return options
        case .station(_, let station):
            switch station {
            case .survival:
                return [ChoiceOption(title: "Drink from the trough", detail: "Survival", action: .drink)]
            case .crafting:
                return [ChoiceOption(title: "Try the crafting meter", detail: "Craftsmanship", action: .craft(.practice, success: false))]
            case .weapons:
                return Self.trainingWeapons.enumerated().map { index, skill in
                    let tier = player.proficiencies.tier(skill)
                    return ChoiceOption(title: "Train with the \(skill.displayName.lowercased())",
                                        detail: tier == .untrained ? "Untrained" : tier.rawValue.capitalized,
                                        action: .prelude(index))
                }
            default:
                let detail = station.stat.map { "+1 \($0.displayName)" } ?? ""
                return [ChoiceOption(title: "Spend the day here", detail: detail, action: .prelude(0))]
            }
        case .showcase:
            return SessionShowcase.allCases.map {
                ChoiceOption(title: $0.title, detail: $0.stat.displayName, action: .prelude($0.rawValue))
            }
        case .privateSession:
            return [
                ChoiceOption(title: "Do what you planned, cleanly", detail: "Your showcase", action: .prelude(0)),
                ChoiceOption(title: "Do something they won't forget", detail: "Charisma · big risk, big reward", action: .prelude(1)),
            ]
        case .score, .sponsorReveal:
            return [ChoiceOption(title: "Continue", action: .prelude(0))]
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
            return [ChoiceOption(title: "Launch into the arena", action: .prelude(0))]
        }
    }

    /// On the mentor's path only today's station is open; on your own, any station you haven't worked.
    func isStationOpen(_ station: TrainingStation, day: Int, _ state: GameState) -> Bool {
        guard let training = state.training else { return false }
        switch training.path {
        case .mentor: return station == TrainingStation.mentorPlan(day: day)
        case .own: return !training.used.contains(station)
        case nil: return false
        }
    }

    /// Arena buttons in the Training Center stay grey until their station has been worked.
    func isTaught(_ button: TrainingButton, _ state: GameState) -> Bool {
        state.training?.taught.contains(button) ?? false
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
            enterPrelude(.mentor, &state)

        case .mentor:
            guard state.mentorOptions.indices.contains(index) else { return }
            let name = state.mentorOptions[index]
            state.mentor = name
            applyMentorPerk(&state)
            enterPrelude(.train, &state)

        case .train:
            if index == 0 {
                enterPrelude(.allianceTutorial(step: 0), &state)
            } else {
                state.flags.insert("mentorAdvice")
                state.addLog("\"Fine. Then you'd better know the ground.\" \(mentorName(state)) spreads out maps of old arenas and makes you memorize every water source. You'll start the Games seeing more of the map.", .success)
                enterPrelude(.training(day: 1), &state)
            }

        case .allianceTutorial(let step):
            resolveAllianceStep(step, &state)
            if step + 1 < Self.allianceTutorialSteps {
                enterPrelude(.allianceTutorial(step: step + 1), &state)
            } else {
                state.addLog("\"That's the job,\" \(mentorName(state)) says. \"Friends in there, friends out here. Neither one is guaranteed.\"")
                enterPrelude(.training(day: 1), &state)
            }

        case .training(let day):
            guard var training = state.training else { return }
            guard training.path != nil else {
                training.path = index == 0 ? .mentor : .own
                state.training = training
                state.addLog(index == 0
                    ? "\"Good. Survival, then crafting, then weapons. One a day. Don't argue.\" The \(TrainingStation.mentorPlan(day: day).title) station lights up across the gym."
                    : "\"Your funeral,\" \(mentorName(state)) says. \"Pick what you'll need. One station a day.\"", .system)
                return
            }
            guard let station = TrainingStation.at(training.position), isStationOpen(station, day: day, state) else { return }
            enterPrelude(.station(day: day, station), &state)

        case .station(let day, let station):
            if station == .weapons {
                guard Self.trainingWeapons.indices.contains(index) else { return }
                trainWeapon(Self.trainingWeapons[index], day: day, &state)
                return
            }
            guard station != .survival, station != .crafting else { return }
            completeStation(station, day: day, &state)

        case .showcase:
            let showcase = SessionShowcase(rawValue: index) ?? .weapon
            state.flags.insert("showcase-\(showcase.rawValue)")
            state.addLog(showcase == .weapon ? "You rehearse with your weapon until it feels like part of your arm."
                : showcase == .agility ? "You walk the obstacle course in your head until you could run it blind."
                : showcase == .clever ? "You lie awake working out something the Gamemakers have never seen."
                : "You go over every snare, shelter, and edible root you know.")
            enterPrelude(.privateSession, &state)

        case .privateSession:
            runPrivateSession(stunt: index == 1, &state)
            enterPrelude(.score, &state)

        case .score:
            enterPrelude(.interview, &state)

        case .interview:
            let before = state.player.sponsorFavor
            runInterview(index, &state)
            enterPrelude(.sponsorReveal(before: before, after: state.player.sponsorFavor), &state)

        case .sponsorReveal:
            enterPrelude(.launch, &state)

        case .launch:
            beginBloodbath(&state)
        }
    }

    // MARK: - Mentor

    func applyMentorPerk(_ state: inout GameState) {
        guard let perk = mentorPerk(state) else { return }
        let name = mentorName(state)
        if let stat = perk.stat {
            state.player.tribute.stats[stat] = min(10, state.player.tribute.stats[stat] + 1)
            refreshMaxHealth(&state)
            state.addLog("\(name) spends the whole ride drilling you. (+1 \(stat.displayName))", .success)
        } else if let favor = perk.favor {
            addFavor(favor, &state)
            state.addLog("\(name) is already on the phone to the Capitol, calling in favors. (+\(favor) sponsor favor)", .success)
        } else if let skill = perk.weapon {
            let next = raiseTier(skill, &state)
            state.addLog("\(name) hands you a \(skill.displayName.lowercased()) in the dining car and corrects your grip until it's right. (\(skill.displayName): \(next.rawValue.capitalized))", .success)
        } else if perk.gifts == "medicine" {
            state.addLog("\"If you get hurt, I'll get you medicine. That's a promise,\" \(name) says.", .success)
        } else {
            state.addLog("\"Give the sponsors any reason at all, and I'll get you a parachute,\" \(name) says.", .success)
        }
    }

    @discardableResult
    func raiseTier(_ skill: Skill, _ state: inout GameState) -> ProficiencyTier {
        let next: ProficiencyTier = switch state.player.tribute.proficiencies.tier(skill) {
        case .untrained: .trained
        case .trained, .expert: .expert
        }
        state.player.tribute.proficiencies[skill] = next
        return next
    }

    func refreshMaxHealth(_ state: inout GameState) {
        state.player.tribute.maxHealth = Tribute.maxHealth(for: state.player.tribute.stats, isPlayer: true)
        state.player.tribute.health = state.player.tribute.maxHealth
    }

    // MARK: - Alliance tutorial

    private func allianceLesson(_ step: Int, _ state: GameState) -> String {
        let mentor = mentorName(state)
        let partner = districtPartner(state)
        let partnerName = partner?.name ?? "your district partner"
        switch step {
        case 0:
            return "\(mentor) nods at \(partnerName) across the table. \"Lesson one: allies. In there, you can ask anyone to team up, but strangers want a reason. Your district partner is the easiest yes you'll get. Allies fight beside you and keep watch at night, but they get hungry and they get nervous. Let their trust slip and they'll turn on you.\""
        case 1:
            return "\"Lesson two: trust is earned. Share food, keep them alive, and don't kill anyone from their district. Watch.\" \(mentor) pushes a plate toward you and tips a head at \(partnerName)."
        default:
            return "\"Lesson three: sponsors. Every time you do something brave or clever or cruel enough to get the Capitol talking, your favor goes up. When it's high enough, I can buy you a parachute: medicine, water, a weapon. Kill a lot and they'll love you; show mercy and some of them won't. Now go wave at the cameras when we pull in.\""
        }
    }

    private func resolveAllianceStep(_ step: Int, _ state: inout GameState) {
        guard let partner = districtPartner(state), let i = state.index(of: partner.id) else {
            if step == 2 { addFavor(4, &state) }
            return
        }
        switch step {
        case 0:
            state.tributes[i].trust = min(100, state.tributes[i].trust + 10)
            state.tributes[i].metPlayer = true
            state.addLog("\(partner.name) studies you for a long moment. \"Let's see how it goes in there,\" \(partner.gender.subject) says. Not a yes. Not a no.", .success)
        case 1:
            state.tributes[i].trust = min(100, state.tributes[i].trust + 20)
            state.addLog("You slide half your dinner across. \(partner.name) hesitates, then eats. Something between you loosens.", .success)
        default:
            addFavor(4, &state)
            state.addLog("The train glides into the Capitol and the crowd on the platform screams. You wave. They scream louder. (+4 sponsor favor)", .success)
        }
    }

    // MARK: - Training Center

    /// Walking the gym and trying out buttons you've been taught. Returns true when the action was a Training Center action.
    func performInTraining(_ action: PlayerAction, _ stage: PreludeStage, _ state: inout GameState) -> Bool {
        switch (stage, action) {
        case (.training, .move(let direction)):
            guard var training = state.training, training.path != nil else { return true }
            let target = training.position.moved(direction)
            guard TrainingState.contains(target) else { return true }
            training.position = target
            state.training = training
            if let station = TrainingStation.at(target) {
                state.addLog("You walk over to the \(station.title) station.")
            }
            return true
        case (.station(let day, .survival), .drink):
            state.player.tribute.stats[.survival] = min(10, state.player.tribute.stats[.survival] + 1)
            state.training?.taught.insert(.drink)
            state.addLog("The trainer fills a cup from the trough and makes you study it before you drink. \"Still water near a dead animal? Boil it. A stream with no insects? Walk away. When you see a Drink button out there, it's one turn, and it's only as safe as the water.\" (+1 Survival)", .success)
            completeStation(.survival, day: day, quiet: true, &state)
            return true
        case (.station(let day, .crafting), .craft(_, let success)):
            state.player.tribute.stats[.craftsmanship] = min(10, state.player.tribute.stats[.craftsmanship] + 1)
            state.training?.taught.insert(.craft)
            state.addLog(success
                ? "The needle settles in the band and holds. The trainer grunts. \"Good hands.\""
                : "The needle slips out of the band. \"Again,\" the trainer says, and the third time it holds.", success ? .success : .narration)
            state.addLog("\"At night, anyone can carve a spear or set a snare. During the day, out in the open, only the skilled can. With Craftsmanship 6 or more, you'll have a Craft button: snares for food, traps for tributes, spears if you've got a blade. Each one takes a turn.\" (+1 Craftsmanship)", .success)
            completeStation(.crafting, day: day, quiet: true, &state)
            return true
        case (.training, .drink):
            if isTaught(.drink, state) { state.addLog("You drink from the trough. Clean, cold, and tasting faintly of chlorine.") }
            return true
        case (.training, .search):
            if isTaught(.search, state) { state.addLog("You search the plant table and pick out the safe ones without looking at the cards.") }
            return true
        case (.training, .rest):
            if isTaught(.rest, state) { state.addLog("You rest against a wall, painted to match it so well that a Career walks right past.") }
            return true
        case (.training, .craft(_, let success)):
            if isTaught(.craft, state) {
                state.addLog(success ? "You knock together a practice snare in a few quick moves." : "Your practice snare unravels. Out there, that's a wasted turn.")
            }
            return true
        default:
            return false
        }
    }

    private func stationLesson(_ station: TrainingStation, _ state: GameState) -> String {
        switch station {
        case .survival:
            "The survival station: fire pits, a water trough, a trainer who hasn't smiled in years. \"Most of you won't die of a spear,\" she says. \"You'll die of thirst, or of the water you drank to fix it.\""
        case .crafting:
            "The crafting station is all rope, wire, and green branches. The trainer hands you a frame with a needle that sags the second you stop pushing it. \"Keep it in the band. Push, ease off, push. That's every knot you'll ever tie.\""
        case .weapons:
            "The weapons station. Racks of everything the Capitol has ever handed a child to kill with, and a padded dummy on a spring. \"Pick one,\" the trainer says."
        case .plants:
            "The edible plants station: trays of leaves, roots, and berries, half of them lethal. You learn what to Search for, and what to leave on the bush."
        case .camouflage:
            "The camouflage station. Mud, berry juice, and patience. You learn to Rest where no one will think to look."
        case .climbing:
            "The climbing wall and the ropes. Your palms are raw by noon."
        case .careers:
            "You take a seat near the weapons racks and just watch the Careers work."
        }
    }

    private func completeStation(_ station: TrainingStation, day: Int, quiet: Bool = false, _ state: inout GameState) {
        if !quiet, let stat = station.stat {
            state.player.tribute.stats[stat] = min(10, state.player.tribute.stats[stat] + 1)
            if let button = station.teaches { state.training?.taught.insert(button) }
            state.addLog("A full day at the \(station.title) station. (+1 \(stat.displayName))", .success)
            if station == .careers,
               let career = state.tributes.first(where: { $0.isCareer && $0.district != state.player.tribute.district }) {
                state.addLog("You learn a lot watching \(career.name) of District \(career.district). Mostly that you don't want to meet them in there.")
            }
        }
        state.training?.used.insert(station)
        endTrainingDay(day, &state)
    }

    private func endTrainingDay(_ day: Int, _ state: inout GameState) {
        refreshMaxHealth(&state)
        if day >= Self.trainingDays {
            enterPrelude(.showcase, &state)
        } else {
            enterPrelude(.training(day: day + 1), &state)
        }
    }

    private func trainWeapon(_ skill: Skill, day: Int, _ state: inout GameState) {
        let next = raiseTier(skill, &state)
        state.training?.taught.insert(.fight)
        state.training?.practiceWeapon = content.signatureWeapon(for: skill)
        state.addLog("You work the \(skill.displayName.lowercased()) until your arms shake. (\(skill.displayName): \(next.rawValue.capitalized))", .success)
        state.addLog("\"Now hit something,\" the trainer says, and kicks the dummy toward you. \"Same buttons as out there. Attack, Defend. When they go down, you'll choose: show mercy, or end it.\"", .system)
        startPracticeBout(&state)
    }

    func startPracticeBout(_ state: inout GameState) {
        let player = state.player.tribute
        let combat = CombatState(
            combatants: [
                Combatant(id: GameEngine.playerID, name: player.name, side: .player, tributeID: GameEngine.playerID,
                          health: player.health, maxHealth: player.maxHealth),
                Combatant(id: Self.dummyID, name: "Training Dummy", side: .enemy,
                          health: Self.dummyHealth, maxHealth: Self.dummyHealth),
            ],
            canParley: false, canFlee: false, practice: true
        )
        state.phase = .combat(combat)
    }

    func endPracticeBout(_ state: inout GameState) {
        let day = state.training?.day ?? Self.trainingDays
        state.training?.practiceWeapon = nil
        state.training?.used.insert(.weapons)
        endTrainingDay(day, &state)
    }

    // MARK: - Session and interview

    private func runPrivateSession(stunt: Bool, _ state: inout GameState) {
        let player = state.player.tribute
        let showcase = SessionShowcase.allCases.first { state.flags.contains("showcase-\($0.rawValue)") } ?? .weapon
        var total = state.rng.d10() + effectiveStat(showcase.stat, state)
        if showcase == .weapon, let skill = player.proficiencies.bestWeaponSkill {
            total += player.proficiencies.tier(skill).checkBonus
        }
        if stunt {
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
    }

    private func runInterview(_ index: Int, _ state: inout GameState) {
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
    }

    /// Ends the prelude and raises the plate.
    func beginBloodbath(_ state: inout GameState) {
        state.day = 1
        state.turn = 0
        state.training = nil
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
