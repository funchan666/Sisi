import UIKit

struct CityGuide: Decodable {
    let id: String
    let name: String
    let city: String
    let room: Station
    let portrait: String
    let focus: CGFloat
}

private struct GuideProfile: Decodable {
    let guide: CityGuide
    let story: String
    let credit: String
    let colorPhoto: String
    let colorTitle: String
    let rgb: Int
    let colorAuthor: String
    let clues: String
    let following: Bool
}

private struct BlockedGuide: Decodable {
    let id: String
    let name: String
    let city: String
}

private struct PhotoQuestion: Decodable {
    let id: String
    let title: String
}

private struct PhotoAnswer: Decodable {
    let text: String
}

final class GuidePanel: UIStackView {
    private let ink: UIColor
    private let owner: UUID?
    private let fetch: @MainActor (UUID) async throws -> UIView?
    private var request: Task<Void, Never>?
    private var empty = false
    var whenEmpty: (() -> Void)? {
        didSet { if empty { whenEmpty?() } }
    }

    init(ink: UIColor, fetch: @escaping @MainActor (UUID) async throws -> UIView?) {
        self.ink = ink
        self.owner = Cloud.shared.user
        self.fetch = fetch
        super.init(frame: .zero)
        axis = .vertical
        spacing = 8
    }

    required init(coder: NSCoder) {
        ink = .printInk
        owner = nil
        fetch = { _ in nil }
        super.init(coder: coder)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        request?.cancel()
        guard window != nil else {
            arrangedSubviews.forEach { $0.removeFromSuperview() }
            return
        }
        reload()
    }

    private func reload() {
        request?.cancel()
        arrangedSubviews.forEach { $0.removeFromSuperview() }
        empty = false
        guard let owner, owner == Cloud.shared.user else { isHidden = true; return }
        isHidden = false
        let loading = Print.text("Finding guides…", size: 15, color: ink)
        addArrangedSubview(loading)
        let fetch = self.fetch
        request = Task { [weak self] in
            defer { loading.removeFromSuperview() }
            do {
                let content = try await fetch(owner)
                guard let self, !Task.isCancelled, owner == Cloud.shared.user, self.window != nil else { return }
                if let content {
                    self.addArrangedSubview(content)
                } else {
                    loading.removeFromSuperview()
                    self.empty = true
                    self.isHidden = true
                    self.whenEmpty?()
                }
            } catch {
                guard let self, !Task.isCancelled, owner == Cloud.shared.user, self.window != nil else { return }
                self.addArrangedSubview(Print.text("Can’t load guides. Check your connection.", size: 15, color: self.ink))
                self.addArrangedSubview(Print.control("Retry guides", ink: self.ink) { [weak self] in self?.reload() })
            }
        }
    }
}

extension WalkPage {
    func followedGuideList() -> GuidePanel {
        GuidePanel(ink: ink) { [weak self] owner in
            let guides: [CityGuide] = try await Cloud.shared.guides(.following, owner: owner)
            guard let self, !Task.isCancelled, !guides.isEmpty else { return nil }
            return Print.column([Print.display("Guides you follow", size: 22, color: self.ink),
                                 Print.text("Fictional Sisi guides", size: 15, color: self.ink),
                                 self.guideGrid(guides), ProgramPhoto.retryRow(ink: self.ink)], gap: 10)
        }
    }

    fileprivate func emptyGuideGroup() -> UIView {
        let manage = Print.control("Manage blocked guides", ink: ink) { [weak self] in
            self?.push(BlockedPage())
        }
        return Print.column([Print.text("No visible guides in this group.", size: 15, color: ink), manage], gap: 6)
    }

    func guidePreview(_ rooms: [Station], excluding covers: [String] = []) -> UIView {
        GuidePanel(ink: ink) { [weak self] owner in
            let visible: [CityGuide] = try await Cloud.shared.guides(.browse, owner: owner)
            guard let self, !Task.isCancelled, let first = visible.first else { return nil }
            let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
            let picks = rooms.enumerated().compactMap { index, room -> CityGuide? in
                let available = visible.filter { $0.room == room }
                let fresh = available.filter { !covers.contains($0.portrait) }
                let group = fresh.isEmpty ? available : fresh
                guard !group.isEmpty else { return nil }
                return group[(day + index) % group.count]
            }
            let shown = picks.isEmpty ? Array(visible.prefix(2)) : picks
            return self.guideSection(shown, total: visible.count, opening: shown.first?.room ?? first.room)
        }
    }

    func roomGuides(_ room: Station) -> UIView {
        GuidePanel(ink: ink) { [weak self] owner in
            let visible: [CityGuide] = try await Cloud.shared.guides(.browse, owner: owner)
            guard !Task.isCancelled, !visible.isEmpty else { return nil }
            return self?.guideSection(visible.filter { $0.room == room }, total: visible.count, opening: room)
        }
    }

    private func guideSection(_ guides: [CityGuide], total: Int, opening room: Station) -> UIView {
        let browse = Print.control("See all \(total)", ink: ink) { [weak self] in
            self?.push(GuideDirectoryPage(room))
        }
        browse.accessibilityLabel = "Browse all \(total) fictional city guides"
        let heading = adaptive([Print.display("City guides", size: 23, color: ink), Print.trailing(browse)],
                               minimum: 130, equal: false)
        let note = Print.text("Try a photo walk with a fictional Sisi guide.", size: 15, color: ink)
        return Print.column([heading, note, guideGrid(guides)], gap: 9)
    }

    fileprivate func guideGrid(_ guides: [CityGuide]) -> UIView {
        guard !guides.isEmpty else { return emptyGuideGroup() }
        let rows = Print.column([], gap: 12)
        for start in stride(from: 0, to: guides.count, by: 2) {
            let pair = guides[start...].prefix(2)
            rows.addArrangedSubview(adaptive(pair.map { guideCard($0, single: pair.count == 1) }, minimum: 134))
        }
        return rows
    }

    private func guideCard(_ guide: CityGuide, single: Bool) -> PrintAction {
        let portrait = ProgramCover(guide.portrait, tint: guide.room.theme, focus: guide.focus, pixels: 600)
        portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor, multiplier: 0.95).isActive = true
        let name = Print.display(guide.name, size: 21, color: .ink, design: .serif)
        let city = Print.text(guide.city, size: 15, weight: .medium, color: .ink)
        let caption = Print.inset([name, city], on: guide.room.theme, pad: 11, gap: 2)
        let face: UIStackView
        if single {
            let size = portrait.widthAnchor.constraint(equalToConstant: 96)
            size.priority = UILayoutPriority(765)
            size.isActive = true
            face = Print.row([portrait, caption], gap: 0, equal: false)
            face.alignment = .center
            face.backgroundColor = guide.room.theme
            portrait.widthAnchor.constraint(lessThanOrEqualTo: face.widthAnchor, multiplier: 0.34).isActive = true
        } else {
            face = Print.column([portrait, caption], gap: 0)
        }
        let card = PrintAction(face, label: guide.name + ", " + guide.city,
                               detail: "Fictional Sisi guide") { [weak self] in
            guard let self, let owner = self.cloud.user else { return }
            self.push(GuideProfilePage(guide.id, owner: owner))
        }
        card.accessibilityHint = "Open the profile to follow, ask photo questions or try a color walk"
        return card
    }
}

extension BlockedPage {
    func blockedGuides() -> GuidePanel {
        GuidePanel(ink: ink) { [weak self] owner in
            let hidden: [BlockedGuide] = try await Cloud.shared.guides(.blocked, owner: owner)
            guard let self, !Task.isCancelled, !hidden.isEmpty else { return nil }
            return self.guideRows(hidden, owner: owner)
        }
    }

    private func guideRows(_ hidden: [BlockedGuide], owner: UUID) -> UIView {
        let section = Print.column([Print.display("Blocked guides", size: 22)], gap: 12)
        for guide in hidden {
            let label = Print.column([
                Print.text(guide.name, size: 18, weight: .heavy),
                Print.text(guide.city + " · Sisi guide", size: 15)
            ], gap: 3)
            let unblock = Print.control("Unblock", ink: .ink, fill: .spearmint) { [weak self] in
                guard let self, self.cloud.user == owner else { return }
                self.notice("Unblock " + guide.name + "?", "This guide can appear in City, Find friends and Rooms again.",
                            confirm: "Unblock") { [weak self] in
                    guard let self, self.cloud.user == owner else { return }
                    self.performWork("Unblocking…") { [weak self] in
                        guard let self else { return }
                        let ok: Bool = try await self.cloud.guides(.unblock, owner: owner, id: guide.id)
                        guard ok, self.cloud.user == owner else { throw WalkError.unavailable }
                        self.refresh()
                        UIAccessibility.post(notification: .announcement, argument: guide.name + " unblocked")
                    }
                }
            }
            unblock.accessibilityLabel = "Unblock guide " + guide.name
            section.addArrangedSubview(adaptive([label, unblock], minimum: 130))
        }
        return section
    }
}

private final class GuideDirectoryPage: WalkPage {
    private var selected: Station
    private let choices = Print.column([], gap: 10)

    init(_ room: Station) {
        selected = room
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("City guides")
        body.addArrangedSubview(Print.text("Choose a fictional Sisi photographer and try their three-photo walk."))
        body.addArrangedSubview(choices)
        body.addArrangedSubview(ProgramPhoto.retryRow(ink: ink))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        showGuides()
    }

    private func showGuides() {
        choices.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let themes: [(Station, String)] = [(.blue, "Night"), (.market, "Market"), (.vinyl, "Music"), (.rain, "Rain")]
        let filters = themes.map { room, name in
            Print.option(name, selected: room == selected) { [weak self] in
                guard let self, self.selected != room else { return }
                self.selected = room
                self.showGuides()
                UIAccessibility.post(notification: .layoutChanged, argument: self.choices.arrangedSubviews.last)
            }
        }
        choices.addArrangedSubview(adaptive(filters, minimum: 68))
        let room = selected
        choices.addArrangedSubview(GuidePanel(ink: ink) { [weak self] owner in
            let guides: [CityGuide] = try await Cloud.shared.guides(.browse, owner: owner)
            guard let self, self.selected == room, !Task.isCancelled else { return nil }
            return self.guideGrid(guides.filter { $0.room == room })
        })
    }
}

private final class GuideProfilePage: MemberPage {
    private let id: String
    private let owner: UUID
    private var request: Task<Void, Never>?
    private let interactions = Print.column([], gap: 8)
    private let controls = Print.column([], gap: 0)
    private weak var askButton: UIButton?
    private let questions = Print.column([], gap: 10)
    private let exchange = Print.column([], gap: 6)
    private var changingRelation = false

    override func allowsBackNavigation() -> Bool { !changingRelation }

    init(_ id: String, owner: UUID) {
        self.id = id
        self.owner = owner
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        request?.cancel()
    }

    override func refresh() {
        request?.cancel()
        clear()
        for stack in [exchange, questions, controls, interactions] {
            stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        }
        header("Opening profile…")
        let owner = self.owner
        let id = self.id
        request = Task { [weak self] in
            do {
                let profile: GuideProfile = try await Cloud.shared.guides(.profile, owner: owner, id: id)
                guard let self, !Task.isCancelled, self.cloud.user == owner else { return }
                guard profile.guide.id == id else { throw WalkError.unavailable }
                self.clear()
                self.render(profile)
            } catch {
                guard let self, !Task.isCancelled, self.cloud.user == owner else { return }
                self.clear()
                self.header("Guide unavailable")
                let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in self?.refresh() }
                self.body.addArrangedSubview(self.emptyState("Can’t open this profile",
                    "Check your connection or go back to choose another guide.", art: "Detective", layout: .section, action: retry))
            }
        }
    }

    private func render(_ profile: GuideProfile) {
        let guide = profile.guide
        title = guide.name
        let cover = ProgramCover(guide.portrait, tint: guide.room.theme, focus: guide.focus,
                                 label: "Illustrative portrait for " + guide.name)
        addCover(cover, showsBack: true)
        let aspect = cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 0.79)
        aspect.priority = .defaultHigh
        let limit = cover.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor,
                                                  multiplier: 0.38)
        limit.priority = UILayoutPriority(990)
        NSLayoutConstraint.activate([aspect, limit, cover.heightAnchor.constraint(greaterThanOrEqualToConstant: 142)])

        let identity = Print.column([
            Print.display(guide.name, size: 34, design: .serif),
            Print.text(guide.city + " · Fictional Sisi guide", size: 16, weight: .bold)
        ], gap: 3)
        body.addArrangedSubview(Print.sideBySide(identity, art: "FieldMap", width: 62))
        renderControls(guide, following: profile.following)
        interactions.addArrangedSubview(controls)
        let hint = "Message opens free photo Q&A. Voice and video let you check your mic and camera privately."
        interactions.addArrangedSubview(Print.text(hint, size: 15, color: .printInk.withAlphaComponent(0.82)))
        body.addArrangedSubview(interactions)
        body.addArrangedSubview(Print.text("“\(profile.story)”", size: 19))
        let shade = Shade(rgb: profile.rgb)
        let invite = inviteToWalk(shade)
        invite.accessibilityHint = "Choose a friend and review this color invitation"
        body.addArrangedSubview(invite)
        let photo = ProgramPhoto(profile.colorPhoto, tint: guide.room.theme, ratio: 0.64, pixels: 960, label: profile.colorTitle)
        let caption = Print.inset([
            Print.display(profile.colorTitle, size: 24, color: shade.foreground),
            Print.text(shade.hex, size: 15, weight: .bold, color: shade.foreground, mono: true),
            Print.text(profile.clues, size: 16, color: shade.foreground)
        ], on: shade.color, pad: 15)
        let brief = Print.column([photo, caption], gap: 0)
        brief.layer.cornerRadius = 16
        brief.layer.cornerCurve = .continuous
        brief.clipsToBounds = true
        body.addArrangedSubview(brief)
        body.addArrangedSubview(Print.button("Try " + guide.name + "’s walk") { [weak self] in
            guard let self, self.cloud.user == self.owner else { return }
            self.hunt(shade)
        })
        body.addArrangedSubview(Print.text("Portrait by " + profile.credit + "\nColor photo by " + profile.colorAuthor, size: 14))
    }

    private func renderControls(_ guide: CityGuide, following: Bool) {
        let follow = Print.quickLink(following ? "Following" : "Follow", art: "Walker",
                                     on: following ? .lilac : .lemonade) { [weak self] in
            guard let self, self.cloud.user == self.owner, !self.working else { return }
            if following {
                self.notice("Unfollow " + guide.name + "?", "Remove this guide from Me → Following.",
                            confirm: "Unfollow") { [weak self] in self?.followGuide(guide, false) }
            } else { self.followGuide(guide, true) }
        }
        if following { follow.accessibilityTraits.insert(.selected) }
        follow.accessibilityHint = following ? "Unfollow this guide" : "Save this guide in Me, Following"
        let message = Print.quickLink("Message", art: "Mailbox", on: .petal) { [weak self] in
            self?.toggleQuestions(guide)
        }
        message.accessibilityHint = "Show or hide free photo questions and prewritten tips"
        message.accessibilityValue = questions.superview == nil ? "Collapsed" : "Expanded"
        askButton = message
        let actions = profileActions(name: guide.name, follow: follow, message: message, call: { [weak self] kind in
            guard let self, self.cloud.user == self.owner, !self.working else { return }
            self.push(CallPage(.guide(guide), kind: kind))
        }, report: { [weak self] in self?.reportGuide(guide) },
           block: { [weak self] in self?.blockGuide(guide) })
        controls.arrangedSubviews.forEach { $0.removeFromSuperview() }
        controls.addArrangedSubview(actions)
    }

    private func followGuide(_ guide: CityGuide, _ following: Bool) {
        guard cloud.user == owner else { return }
        performWork(following ? "Following…" : "Unfollowing…") { [weak self] in
            guard let self, self.navigationController?.topViewController === self else { return }
            try await self.updateRelation(following ? .follow : .unfollow)
            guard self.navigationController?.topViewController === self else { return }
            self.renderControls(guide, following: following)
            UIAccessibility.post(notification: .announcement, argument: (following ? "Following " : "Unfollowed ") + guide.name)
        }
    }

    private func updateRelation(_ action: Cloud.GuideAction, reason: String? = nil) async throws {
        changingRelation = true
        view.isUserInteractionEnabled = false
        defer {
            changingRelation = false
            view.isUserInteractionEnabled = true
        }
        let ok: Bool = try await cloud.guides(action, owner: owner, id: id, reason: reason)
        guard ok, cloud.user == owner else { throw WalkError.unavailable }
    }

    private func toggleQuestions(_ guide: CityGuide) {
        guard cloud.user == owner, !working else { return }
        if questions.superview != nil {
            questions.removeFromSuperview()
            questions.arrangedSubviews.forEach { $0.removeFromSuperview() }
            exchange.arrangedSubviews.forEach { $0.removeFromSuperview() }
            askButton?.accessibilityValue = "Collapsed"
            view.layoutIfNeeded()
            scrollToHeading(interactions, animated: !UIAccessibility.isReduceMotionEnabled)
            UIAccessibility.post(notification: .layoutChanged, argument: askButton)
            return
        }
        performWork("Opening photo Q&A…") { [weak self] in
            guard let self else { return }
            let topics: [PhotoQuestion] = try await self.cloud.guides(.questions, owner: self.owner, id: guide.id)
            guard !topics.isEmpty else { throw WalkError.unavailable }
            guard self.cloud.user == self.owner, self.navigationController?.topViewController === self else { return }
            self.showQuestions(topics, guide: guide)
        }
    }

    private func showQuestions(_ topics: [PhotoQuestion], guide: CityGuide) {
        questions.addArrangedSubview(Print.display("Free photo Q&A", size: 22))
        questions.addArrangedSubview(Print.text("Prewritten tips for " + guide.name + "’s photo walk.", size: 15))
        questions.addArrangedSubview(exchange)
        for topic in topics {
            let row = Print.column([], gap: 0)
            let option = Print.control(topic.title) { [weak self, weak row] in
                guard let self, let row, row.superview === self.questions, self.cloud.user == self.owner else { return }
                self.performWork("Getting tip…") { [weak self, weak row] in
                    guard let self, let row else { return }
                    let reply: PhotoAnswer = try await self.cloud.guides(.answer, owner: self.owner, id: guide.id, question: topic.id)
                    guard self.cloud.user == self.owner, self.navigationController?.topViewController === self,
                          row.superview === self.questions else { return }
                    row.removeFromSuperview()
                    self.showTip(topic.title, reply: reply.text, guide: guide)
                }
            }
            row.addArrangedSubview(option)
            questions.addArrangedSubview(row)
        }
        questions.addArrangedSubview(Print.control("Close Q&A") { [weak self] in self?.toggleQuestions(guide) })
        interactions.addArrangedSubview(questions)
        askButton?.accessibilityValue = "Expanded"
        view.layoutIfNeeded()
        scrollToHeading(questions, animated: !UIAccessibility.isReduceMotionEnabled)
        UIAccessibility.post(notification: .layoutChanged, argument: questions.arrangedSubviews.first)
    }

    private func showTip(_ question: String, reply: String, guide: CityGuide) {
        guard cloud.user == owner else { return }
        let prompt = Print.inset([Print.text(question, weight: .semibold, color: .paper)], on: .indigoPrint, pad: 12)
        let answer = Print.inset([
            Print.text(guide.name + " · Sisi guide", size: 14, weight: .bold, color: .ink),
            Print.text(reply, color: .ink)
        ], on: guide.room.theme, pad: 12)
        for bubble in [prompt, answer] {
            bubble.layer.cornerCurve = .continuous
            bubble.layer.cornerRadius = 14
        }
        let outgoing = Print.column([prompt], gap: 0)
        outgoing.alignment = .trailing
        let turn = Print.column([outgoing, answer], gap: 6)
        exchange.addArrangedSubview(turn)
        view.layoutIfNeeded()
        scrollToHeading(turn, animated: !UIAccessibility.isReduceMotionEnabled)
        UIAccessibility.post(notification: .layoutChanged, argument: answer.arrangedSubviews.last)
    }

    private func blockGuide(_ guide: CityGuide) {
        guard cloud.user == owner, !working else { return }
        notice("Block " + guide.name + "?",
               "Unfollow this guide and hide them in City, Find friends and Rooms. You can unblock them in Me → Blocked people.",
               confirm: "Block") { [weak self] in self?.hideGuide(guide) }
    }

    private func reportGuide(_ guide: CityGuide) {
        guard cloud.user == owner, !working else { return }
        chooseReportReason(kind: "guide", name: guide.name, owner: owner,
            effect: "We’ll review this guide. You’ll also unfollow and block them.") { [weak self] reason in
            self?.hideGuide(guide, reason: reason)
        }
    }

    private func hideGuide(_ guide: CityGuide, reason: String? = nil) {
        guard cloud.user == owner else { return }
        performWork(reason == nil ? "Blocking…" : "Sending report…") { [weak self] in
            guard let self, self.navigationController?.topViewController === self else { return }
            try await self.updateRelation(reason == nil ? .block : .report, reason: reason)
            guard self.navigationController?.topViewController === self else { return }
            if reason != nil {
                self.returnAfterModeration("Report sent", "The guide was blocked and your report was sent for review.")
            } else {
                self.pop()
                UIAccessibility.post(notification: .announcement, argument: guide.name + " blocked")
            }
        }
    }
}
