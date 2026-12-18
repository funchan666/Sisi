import UIKit

private enum Game: String, CaseIterable {
    case odd, memory, order
    var name: String {
        switch self {
        case .odd: return "Odd one out"
        case .memory: return "Color memory"
        case .order: return "Light ladder"
        }
    }
    var art: String {
        switch self {
        case .odd: return "Detective"
        case .memory: return "MatchPair"
        case .order: return "Steps"
        }
    }
    var tint: UIColor {
        switch self {
        case .odd: return .lemonade
        case .memory: return .petal
        case .order: return .spearmint
        }
    }
    var rule: String {
        switch self {
        case .odd: return "Tap the one square that’s a different shade."
        case .memory: return "Remember a color, hide it, then find it again."
        case .order: return "Tap the colors from darkest to lightest."
        }
    }
}

private struct Challenge {
    let tiles: [Shade]
    let answer: [Int]
    let target: Shade

    init(_ game: Game, seed: Shade, level: Int) {
        let lighter = seed.lab.x < 0.62
        let end = lighter ? 255 : 0
        func tone(_ amount: Double) -> Shade {
            var rgb = 0
            for shift in [16, 8, 0] {
                let value = (seed.rgb >> shift) & 255
                let result = Int((Double(value) + Double(end - value) * amount).rounded())
                rgb |= result << shift
            }
            return Shade(rgb: rgb)
        }
        switch game {
        case .odd:
            let step = [0.36, 0.25, 0.17, 0.11, 0.065][level]
            let index = Int.random(in: 0..<9)
            let odd = tone(step)
            var shades = Array(repeating: seed, count: 9)
            shades[index] = odd
            tiles = shades
            target = odd
            answer = [index]
        case .memory:
            let step = [0.30, 0.235, 0.17, 0.115, 0.07][level]
            let variants = (0..<4).map { tone(Double($0) * step) }.shuffled()
            let index = Int.random(in: 0..<variants.count)
            tiles = variants
            target = variants[index]
            answer = [index]
        case .order:
            let step = [0.23, 0.19, 0.15, 0.115, 0.08][level]
            var variants = (0..<5).map { tone(Double($0) * step) }.shuffled()
            if variants.map({ $0.lab.x }) == variants.map({ $0.lab.x }).sorted() { variants.swapAt(0, 4) }
            tiles = variants
            target = seed
            answer = variants.indices.sorted { variants[$0].lab.x < variants[$1].lab.x }
        }
    }
}

final class ArcadePage: WalkPage {
    override func viewDidLoad() {
        dark = true
        super.viewDidLoad()
        view.backgroundColor = .indigoPrint
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        clear()
        header("Color arcade")
        body.addArrangedSubview(Print.panorama("NightArcade"))
        body.addArrangedSubview(Print.text("Five rounds. No timer. Play with street colors and your own finds.", color: .paper))
        let log = try? book.log()
        if log == nil {
            body.addArrangedSubview(Print.text("Scores are unavailable. You can still play.", color: .lemonade))
        }
        for game in Game.allCases {
            let info = Print.column([Print.display(game.name, size: 25, color: .ink),
                                     Print.text(game.rule, size: 16, color: .ink)], gap: 4)
            var detail = game.rule
            if let score = log?.records[game.rawValue] {
                let best = "Best \(score.best) / 5"
                info.addArrangedSubview(Print.text(best, size: 15, weight: .bold, color: .ink, mono: true))
                detail += " " + best
            }
            let line = Print.sideBySide(info, art: game.art, width: 84, leading: game != .memory)
            let face = Print.inset([line], on: game.tint, pad: 13)
            body.addArrangedSubview(PrintAction(face, label: game.name, detail: detail) { [weak self] in
                self?.push(GamePage(game))
            })
        }
        body.addArrangedSubview(Print.button("My scores", orange: true) { [weak self] in self?.push(ScoresPage()) })
    }
}

private final class ScoresPage: WalkPage {
    override var stock: UIColor { .lemonPaper }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        clear()
        header("My scores")
        guard let log = try? book.log() else {
            let back = Print.control("Back to arcade", ink: .ink, fill: .lemonade) { [weak self] in self?.pop() }
            body.addArrangedSubview(emptyState("Scores unavailable", "We couldn’t open your scores. You can still play.",
                                              art: "Joystick", action: back))
            return
        }
        let plays = log.records.values.reduce(0) { $0 + $1.plays }
        let wins = log.records.values.reduce(0) { $0 + $1.perfect }
        if plays == 0 {
            body.addArrangedSubview(emptyState("Set your first score",
                "Choose a game below. Finish five rounds to record your best score.", art: "Prize", layout: .section))
        } else {
            let text = "\(wins) perfect games in \(plays) plays"
            body.addArrangedSubview(Print.sideBySide(Print.display(text, size: 31), art: "Prize", width: 104))
        }
        for game in Game.allCases {
            guard let record = log.records[game.rawValue] else {
                body.addArrangedSubview(Print.quickLink("Play " + game.name, art: game.art, on: game.tint) { [weak self] in
                    self?.push(GamePage(game))
                })
                continue
            }
            let stats = "\(record.plays) played   ·   \(record.perfect) perfect"
            let best = "\(record.best) / 5"
            let leading = Print.column([Print.display(game.name, size: 23, color: .ink),
                                        Print.text(stats, size: 15, color: .ink)], gap: 4)
            let number = Print.text(best, size: 22, weight: .heavy, color: .ink, mono: true)
            number.textAlignment = .right
            number.setContentHuggingPriority(.required, for: .horizontal)
            let row = Print.row([leading, number], equal: false)
            row.alignment = .center
            let face = Print.inset([row], on: game.tint)
            let entry = PrintAction(face, label: game.name, detail: "Best \(best). \(stats)") {
                [weak self] in self?.push(GamePage(game))
            }
            entry.accessibilityHint = "Start a new game"
            body.addArrangedSubview(entry)
        }
        body.addArrangedSubview(Print.text("Best scores are saved on this iPhone. Tap a game to play.", size: 16))
    }
}

private final class GamePage: WalkPage {
    private let game: Game
    private let owner: String
    private var round = 0
    private var points = 0
    private var board: Challenge
    private var choices: [Int] = []
    private var reviewing = false
    private var memorizing = false
    private var finished = false
    private var record: Score?
    private var revision = 0

    init(_ game: Game) {
        self.game = game
        owner = ColorBook.shared.owner
        board = Challenge(game, seed: Self.nextShade(), level: 0)
        memorizing = game == .memory
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    private static func nextShade() -> Shade {
        if Bool.random(), let find = ColorBook.shared.walks.randomElement()?.finds.randomElement() {
            return find.shade
        }
        let today = ColorQuest.today()
        return ColorQuest.collection(on: today.day).randomElement()?.target ?? today.target
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        render()
    }

    private func render() {
        revision += 1
        clear()
        header(game.name)
        if finished { summary(); return }
        let countLabel = Print.text("Round \(round+1) / 5", size: 16, weight: .bold, color: .ink, mono: true)
        let pointsLabel = Print.text("Score \(points)", size: 16, weight: .bold, color: .ink, mono: true)
        pointsLabel.textAlignment = .right
        body.addArrangedSubview(Print.inset([Print.row([countLabel, pointsLabel])], on: game.tint, pad: 11))
        if memorizing {
            body.addArrangedSubview(Print.text("Hold this color in mind", size: 32, weight: .black))
            let sample = UIView()
            sample.backgroundColor = board.target.color
            sample.heightAnchor.constraint(equalTo: sample.widthAnchor, multiplier: 0.60).isActive = true
            sample.isAccessibilityElement = true
            sample.accessibilityLabel = "Remember " + board.target.hex
            body.addArrangedSubview(sample)
            body.addArrangedSubview(Print.button("Hide & guess", orange: true) { [weak self] in
                self?.memorizing = false
                self?.render()
                self?.scroll.setContentOffset(.zero, animated: false)
            })
            return
        }

        if reviewing {
            let right = choices == board.answer
            body.addArrangedSubview(Print.text(right ? "You got it!" : "Take a closer look", size: 29, weight: .black))
            let indexes = board.answer.map { String($0+1) }.joined(separator: " · ")
            let detail = game == .order ? "Dark to light   \(indexes)" : "Answer   \(indexes)     \(board.target.hex)"
            body.addArrangedSubview(Print.text(detail, size: 17, weight: .bold, mono: true))
        } else {
            let question = game == .memory ? "Which color did you see?" : game.rule
            body.addArrangedSubview(Print.text(question, size: 23, weight: .bold))
        }

        let count = game == .odd ? 3 : (game == .memory ? 2 : 1)
        let version = revision
        let grid = Print.column([], gap: 6)
        for start in stride(from: 0, to: board.tiles.count, by: count) {
            let row = (start..<(start+count)).map { index -> UIView in
                let shade = board.tiles[index]
                var title = "\(index+1)"
                if game == .order, let rank = choices.firstIndex(of: index) {
                    title += "   ·   Pick \(rank+1)"
                } else if reviewing, choices.contains(index) {
                    title += "\nYours"
                }
                let button = Print.link(title, ink: shade.foreground) { [weak self] in
                    guard let self, self.revision == version else { return }
                    self.choose(index)
                }
                button.accessibilityLabel = title.replacingOccurrences(of: "\n", with: ", ") + ", " + shade.hex
                button.backgroundColor = shade.color
                button.isUserInteractionEnabled = !reviewing
                if reviewing { button.accessibilityTraits = .staticText }
                button.heightAnchor.constraint(greaterThanOrEqualToConstant: game == .order ? 56 : 80).isActive = true
                if game != .order {
                    let ratio = button.heightAnchor.constraint(equalTo: button.widthAnchor, multiplier: game == .odd ? 0.86 : 0.72)
                    ratio.priority = .defaultLow
                    ratio.isActive = true
                }
                return button
            }
            grid.addArrangedSubview(Print.row(row, gap: 6))
        }
        body.addArrangedSubview(grid)
        if reviewing {
            let title = round == 4 ? "See score" : "Next round"
            body.addArrangedSubview(Print.button(title, orange: true) { [weak self] in
                guard let self, self.revision == version else { return }
                if self.round == 4 {
                    self.finished = true
                    self.render()
                    self.scroll.setContentOffset(.zero, animated: false)
                }
                else { self.start(self.round+1) }
            })
        } else if game == .order {
            if choices.count == board.tiles.count {
                body.addArrangedSubview(Print.button("Check order", orange: true) { [weak self] in
                    guard let self, self.revision == version else { return }
                    self.grade()
                })
            } else {
                body.addArrangedSubview(Print.text("Picked \(choices.count) of 5", weight: .bold))
            }
            if !choices.isEmpty {
                body.addArrangedSubview(Print.control("Undo last pick") { [weak self] in
                    guard let self, self.revision == version, !self.choices.isEmpty else { return }
                    self.choices.removeLast()
                    self.render()
                })
            }
        }
    }

    private func choose(_ index: Int) {
        guard !reviewing, !finished, !memorizing, !choices.contains(index) else { return }
        choices.append(index)
        if game == .order { render() }
        else { grade() }
    }

    private func grade() {
        guard !reviewing, choices.count == board.answer.count else { return }
        reviewing = true
        let hit = choices == board.answer
        if hit { points += 1 }
        if round == 4 { saveScore() }
        render()
        scroll.setContentOffset(.zero, animated: false)
        UIAccessibility.post(notification: .announcement, argument: hit ? "Correct" : "See the answer above")
    }

    private func saveScore() {
        guard owner == book.owner, record == nil else { return }
        do {
            let log = try book.updateLog { log in
                var current = log.records[game.rawValue] ?? Score()
                current.plays += 1
                current.best = max(current.best, points)
                if points == 5 { current.perfect += 1 }
                log.records[game.rawValue] = current
            }
            record = log.records[game.rawValue]
        } catch {
            record = nil
        }
    }

    private func summary() {
        let result = Print.display("\(points) / 5", size: 48, color: .ink)
        let title = points == 5 ? "Perfect game!" : "Final score"
        let group = Print.column([result, Print.text(title, size: 20, weight: .bold, color: .ink)], gap: 2)
        let line = Print.sideBySide(group, art: points == 5 ? "Prize" : game.art, width: 120)
        body.addArrangedSubview(Print.inset([line], on: game.tint, pad: 18))
        if let record {
            body.addArrangedSubview(Print.text("Best \(record.best)/5   ·   \(record.plays) games   ·   \(record.perfect) perfect", weight: .bold))
        } else {
            body.addArrangedSubview(Print.text("Your score couldn’t be saved."))
            body.addArrangedSubview(Print.control("Retry save") { [weak self] in
                self?.saveScore()
                self?.render()
            })
        }
        body.addArrangedSubview(Print.button("Play again", orange: true) { [weak self] in
            self?.points = 0
            self?.record = nil
            self?.start(0)
        })
        body.addArrangedSubview(Print.swatch(board.target, name: "Last color"))
        body.addArrangedSubview(Print.control("Hunt this shade") { [weak self] in
            guard let self else { return }
            self.hunt(self.board.target)
        })
        body.addArrangedSubview(inviteToWalk(board.target))
    }

    private func start(_ level: Int) {
        round = level
        choices = []
        board = Challenge(game, seed: Self.nextShade(), level: round)
        memorizing = game == .memory
        reviewing = false
        finished = false
        render()
        scroll.setContentOffset(.zero, animated: false)
    }
}
