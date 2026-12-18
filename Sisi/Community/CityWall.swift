import UIKit

extension WalkPage {
    func photo(_ path: String, in target: UIImageView, pixels: CGFloat = 820) {
        let owner = cloud.user
        target.image = nil
        Task { [weak target] in
            do {
                guard target != nil, owner == Cloud.shared.user else { return }
                let image = try await Cloud.shared.memberPhoto(path, pixels: pixels)
                guard owner == Cloud.shared.user else { return }
                target?.image = image
            } catch {
                guard let target, owner == Cloud.shared.user else { return }
                target.accessibilityLabel = "Photo unavailable"
                let message = Print.text("No photo", size: 13, weight: .semibold, color: .ink)
                message.backgroundColor = .paper
                message.textAlignment = .center
                message.numberOfLines = 1
                message.adjustsFontSizeToFitWidth = true
                message.minimumScaleFactor = 0.75
                message.translatesAutoresizingMaskIntoConstraints = false
                target.addSubview(message)
                NSLayoutConstraint.activate([
                    message.centerXAnchor.constraint(equalTo: target.centerXAnchor),
                    message.centerYAnchor.constraint(equalTo: target.centerYAnchor),
                    message.widthAnchor.constraint(lessThanOrEqualTo: target.widthAnchor)
                ])
            }
        }
    }
}

private extension Cloud {
    func memberPhoto(_ path: String, pixels: CGFloat) async throws -> UIImage {
        let data = try await photo(path)
        try Task.checkCancellation()
        guard let image = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: pixels, height: pixels))
        else { throw ServiceError("Couldn’t open photo.") }
        return image
    }
}

private final class WalkPhotosPage: MemberPage {
    private let post: WallCard
    private var index: Int
    private var request: Task<Void, Never>?
    private let picture = UIImageView()
    private let opening = Print.text("Opening photo…", size: 16, color: .paper)
    private let detail = Print.column([], gap: 10)
    private let position = Print.text("", size: 16, weight: .bold, color: .paper, mono: true)
    private lazy var previousButton = Print.control("Previous", ink: .paper) { [weak self] in self?.turn(-1) }
    private lazy var nextButton = Print.control("Next", ink: .paper) { [weak self] in self?.turn(1) }

    init(_ post: WallCard, startingAt index: Int) {
        self.post = post
        self.index = index
        super.init(nibName: nil, bundle: nil)
        dark = true
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header(post.hue)
        position.textAlignment = .center
        body.addArrangedSubview(adaptive([previousButton, position, nextButton], minimum: 84))
        body.addArrangedSubview(picture)
        body.addArrangedSubview(detail)
        if let safety = safetyActions(.post(post)) { body.addArrangedSubview(safety) }
        picture.contentMode = .scaleAspectFit
        picture.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        picture.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        let portrait = picture.heightAnchor.constraint(equalTo: picture.widthAnchor, multiplier: 1.18)
        portrait.priority = .defaultHigh
        opening.textAlignment = .center
        opening.translatesAutoresizingMaskIntoConstraints = false
        picture.addSubview(opening)
        NSLayoutConstraint.activate([
            portrait,
            picture.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor, multiplier: 0.6),
            opening.centerXAnchor.constraint(equalTo: picture.centerXAnchor),
            opening.centerYAnchor.constraint(equalTo: picture.centerYAnchor),
            opening.widthAnchor.constraint(lessThanOrEqualTo: picture.widthAnchor)
        ])
        picture.isAccessibilityElement = true
        picture.isUserInteractionEnabled = true
        for direction: UISwipeGestureRecognizer.Direction in [.left, .right] {
            let gesture = UISwipeGestureRecognizer(target: self, action: #selector(swipe(_:)))
            gesture.direction = direction
            if let back = navigationController?.interactivePopGestureRecognizer { gesture.require(toFail: back) }
            picture.addGestureRecognizer(gesture)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadPhoto()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        request?.cancel()
        picture.image = nil
    }

    @objc private func swipe(_ gesture: UISwipeGestureRecognizer) {
        turn(gesture.direction == .left ? 1 : -1)
    }

    private func turn(_ delta: Int) {
        guard post.photos.indices.contains(index + delta) else { return }
        index += delta
        loadPhoto()
    }

    private func loadPhoto() {
        request?.cancel()
        guard let owner = cloud.user, post.photos.indices.contains(index) else { return }
        let path = post.photos[index]
        picture.image = nil
        picture.isHidden = false
        opening.isHidden = false
        picture.backgroundColor = .indigoPrint
        position.text = "\(index + 1) / \(post.photos.count)"
        previousButton.isEnabled = index > 0
        nextButton.isEnabled = index + 1 < post.photos.count
        detail.arrangedSubviews.forEach { $0.removeFromSuperview() }
        picture.accessibilityLabel = "Opening photo"
        request = Task { [weak self] in
            do {
                let image = try await Cloud.shared.memberPhoto(path, pixels: 2048)
                guard let self, !Task.isCancelled, owner == cloud.user else { return }
                opening.isHidden = true
                picture.image = image
                picture.backgroundColor = .clear
                picture.accessibilityLabel = "\(post.name), \(post.hue), photo \(index + 1)"
                if post.colors.indices.contains(index) {
                    let shade = Shade(rgb: post.colors[index])
                    let action = huntButton(shade)
                    action.setTitle("Find this color · " + shade.hex, for: .normal)
                    detail.addArrangedSubview(action)
                }
                detail.addArrangedSubview(Print.text([post.name, post.city, post.day].filter { !$0.isEmpty }.joined(separator: " · "),
                                                    size: 16, color: .paper))
                UIAccessibility.post(notification: .layoutChanged, argument: picture)
            } catch {
                guard let self, !Task.isCancelled, owner == cloud.user else { return }
                picture.isHidden = true
                detail.addArrangedSubview(Print.text("Photo unavailable. Check your connection or return to the walk.",
                                                    size: 16, color: .paper))
                detail.addArrangedSubview(Print.control("Retry photo", ink: .lemonade) { [weak self] in self?.loadPhoto() })
            }
        }
    }
}

struct ReportTarget {
    let kind: String
    let id: UUID
    let author: UUID
    let name: String

    static func profile(_ id: UUID, name: String) -> Self { Self(kind: "profile", id: id, author: id, name: name) }
    static func post(_ post: WallCard) -> Self { Self(kind: "post", id: post.id, author: post.author, name: post.name) }
    static func comment(_ line: WallLine) -> Self { Self(kind: "comment", id: line.id, author: line.author, name: line.name) }
    static func message(_ line: WallLine) -> Self { Self(kind: "message", id: line.id, author: line.author, name: line.name) }
}

extension WalkPage {
    func moderate(_ command: String, _ args: [String: Any], owner: UUID, completed: @escaping () -> Void) {
        guard cloud.user == owner, navigationController?.topViewController === self else { return }
        guard !working else {
            notice("Still working", "Wait for the current request to finish, then try again.")
            return
        }
        let title = command == "report" ? "Sending report…" : command == "block" ? "Blocking…" : "Unblocking…"
        performWork(title) { [weak self] in
            guard let self, self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
            self.view.isUserInteractionEnabled = false
            defer { self.view.isUserInteractionEnabled = true }
            try await self.cloud.apply(command, args)
            guard self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
            completed()
        }
    }
}

class MemberPage: MediaPage {
    func refresh() {}
    func removeReportedItem(_ target: ReportTarget) -> Bool { false }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }

    func change(_ command: String, _ args: [String:Any], then: (() -> Void)? = nil) {
        performWork { [weak self] in
            guard let self else { return }
            try await self.cloud.apply(command,args)
            if let then { then() } else { self.refresh() }
        }
    }

    func safetyActions(_ target: ReportTarget, onPaper: Bool = false, beforeAction: (() -> Void)? = nil) -> UIView? {
        guard let owner = cloud.user, target.author != owner else { return nil }
        let report = Print.control("Report " + target.kind, ink: onPaper ? .ink : ink) { [weak self] in
            guard let self, self.cloud.user == owner else { return }
            beforeAction?()
            self.report(target)
        }
        let color: UIColor = onPaper ? Shade(rgb: 0xA03028).color : dark ? .petal : .removalInk
        let block = Print.control("Block user", ink: color) { [weak self] in
            guard let self, self.cloud.user == owner else { return }
            beforeAction?()
            self.block(target.author, name: target.name)
        }
        return adaptive([report, block], minimum: 136)
    }

    func memberOptions(_ id: UUID, name: String, post: WallCard? = nil, ink: UIColor = .ink) -> UIButton {
        let more = Print.control("More", ink: ink) { [weak self] in
            self?.showMemberOptions(id, name: name, post: post)
        }
        more.accessibilityLabel = "Report or block " + name
        more.setContentHuggingPriority(UILayoutPriority(760), for: .horizontal)
        more.setContentCompressionResistancePriority(UILayoutPriority(760), for: .horizontal)
        return more
    }

    private func showMemberOptions(_ id: UUID, name: String, post: WallCard?) {
        guard let owner = cloud.user, owner != id, presentedViewController == nil else { return }
        let menu = WalkPage()
        menu.loadViewIfNeeded()
        menu.body.addArrangedSubview(Print.display(name, size: 24))
        @MainActor func option(_ title: String, ink: UIColor = .printInk, action: @escaping @MainActor (MemberPage) -> Void) {
            menu.body.addArrangedSubview(Print.control(title, ink: ink) { [weak self, weak menu] in
                menu?.dismiss(animated: true) {
                    guard let self, self.cloud.user == owner else { return }
                    action(self)
                }
            })
        }
        if let post, post.author == id { option("Report post") { $0.report(.post(post)) } }
        option("Report profile") { $0.report(.profile(id, name: name)) }
        option("Block user", ink: .removalInk) { $0.block(id, name: name) }
        menu.body.addArrangedSubview(Print.control("Cancel") { [weak menu] in menu?.dismiss(animated: true) })
        menu.sheetPresentationController?.detents = [.medium(), .large()]
        present(menu, animated: true)
    }

    func report(_ target: ReportTarget) {
        guard let owner = cloud.user, target.author != owner, presentedViewController == nil,
              navigationController?.topViewController === self else { return }
        let kind = target.kind
        let page = WalkPage()
        page.loadViewIfNeeded()
        page.body.addArrangedSubview(Print.display("Report \(kind)", size: 27))
        page.body.addArrangedSubview(Print.text(target.name, size: 19, weight: .bold))
        page.body.addArrangedSubview(Print.text("Choose the main reason. You can review your report before sending.", size: 16))
        for reason in ["Privacy or location", "Harassment or threats", "Hate or discrimination",
                       "Child safety", "Sexual content", "Impersonation", "Stolen work", "Spam", "Other unsafe content"] {
            page.body.addArrangedSubview(Print.control(reason) { [weak self, weak page] in
                page?.dismiss(animated:true) {
                    guard let self, self.cloud.user == owner else { return }
                    let effect = kind == "profile" ?
                        "You’ll no longer see each other’s profiles or be able to message each other. Unblocking won’t undo this report." :
                        "This \(kind) will be hidden from you and sent for review."
                    self.notice("Send report?", target.name + " · " + reason + "\n\n" + effect, confirm: "Send report") { [weak self] in
                        guard let self, self.cloud.user == owner else { return }
                        let args = ["kind": kind, "id": target.id.uuidString, "reason": reason]
                        self.moderate("report", args, owner: owner) { [weak self] in
                            guard let self else { return }
                            let removed = self.removeReportedItem(target)
                            self.returnAfterModeration("Report sent", "Your report has been sent for review.",
                                                       offerBlock: kind == "profile" ? nil : target.author, stay: removed)
                        }
                    }
                }
            })
        }
        page.body.addArrangedSubview(Print.control("Cancel") { [weak page] in page?.dismiss(animated:true) })
        present(page,animated:true)
    }

    func block(_ id: UUID, name: String) {
        guard let owner = cloud.user, owner != id else { return }
        notice("Block " + name + "?", "You’ll stop following each other. Posts and chats will be hidden. If you unblock them in Me, you’ll need to follow each other again.", confirm:"Block") { [weak self] in
            self?.moderate("block", ["id": id.uuidString], owner: owner) { [weak self] in
                self?.returnAfterModeration("Blocked", "You can manage blocked people in Me under Privacy & safety.")
            }
        }
    }

    private func returnAfterModeration(_ title: String, _ message: String, offerBlock: UUID? = nil, stay: Bool = false) {
        guard let nav = navigationController, nav.topViewController === self,
              let root = nav.viewControllers.first as? WalkPage, let owner = cloud.user else { return }
        let page = stay ? self : root
        let showReceipt = { [weak page] in
            guard let page, page.cloud.user == owner else { return }
            guard let author = offerBlock, author != owner else {
                page.notice(title, message)
                return
            }
            let details = " You can also block this person. You’ll stop following each other, and their posts and chats will be hidden. You can unblock them in Me."
            page.notice(title, message + details, confirm: "Block this person", dismissTitle: "Done") { [weak page] in
                page?.moderate("block", ["id": author.uuidString], owner: owner) { [weak page] in
                    let detail = "You can manage blocked people in Me under Privacy & safety."
                    if let member = page as? MemberPage { member.returnAfterModeration("Blocked", detail) }
                    else { page?.notice("Blocked", detail) }
                }
            }
        }
        if page === self {
            if !stay { refresh() }
            showReceipt()
        } else {
            nav.popToRootViewController(animated: !UIAccessibility.isReduceMotionEnabled)
            if let transition = nav.transitionCoordinator {
                transition.animate(alongsideTransition: nil) { context in
                    if !context.isCancelled { showReceipt() }
                }
            } else { showReceipt() }
        }
    }

    private func photoSpread(_ post: WallCard, expanded: Bool) -> UIView {
        let frames = post.photos.enumerated().map { index, path -> UIView in
            let image = UIImageView()
            image.contentMode = .scaleAspectFill
            image.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            image.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
            if post.colors.indices.contains(index) { image.backgroundColor = Shade(rgb: post.colors[index]).color }
            let pixels: CGFloat = index == 0 ? (expanded ? 1024 : 760) : (expanded ? 640 : 480)
            photo(path, in: image, pixels: pixels)
            let item = PrintAction(image, label: "\(post.hue), photo \(index + 1)") { [weak self] in
                guard let self else { return }
                if expanded { self.push(WalkPhotosPage(post, startingAt: index)) }
                else { self.push(DiscussionPage(post.id)) }
            }
            image.layer.cornerRadius = 0
            item.accessibilityHint = expanded ? "View full photo" : "Open walk and comments"
            return item
        }
        let spread: UIStackView
        if frames.count == 3 {
            let pair = Print.column(Array(frames.dropFirst()), gap: 4)
            pair.distribution = .fillEqually
            spread = Print.row([frames[0], pair], gap: 4, equal: false)
            frames[0].widthAnchor.constraint(equalTo: spread.widthAnchor, multiplier: 0.59).isActive = true
        } else {
            spread = Print.row(frames, gap: 4)
        }
        spread.heightAnchor.constraint(equalTo: spread.widthAnchor, multiplier: expanded ? 0.88 : 0.71).isActive = true
        spread.layer.cornerCurve = .continuous
        spread.layer.cornerRadius = 18
        spread.clipsToBounds = true
        return spread
    }

    func card(_ post: WallCard) -> UIView {
        let expanded = self is DiscussionPage
        let container = Print.column([], gap: 9)
        let author = Print.text(post.name, size: 19, weight: .heavy)
        let place = post.city.isEmpty ? post.hue : post.city + " · " + post.hue
        let date = Print.text(place + " · " + post.day, size: 14, weight: .medium,
                              color: ink.withAlphaComponent(0.78))
        let currentProfile = (self as? ProfilePage)?.id == post.author
        let caption = Print.column([author, date], gap: 4)
        if !currentProfile { caption.addArrangedSubview(Print.profileBadge()) }
        let action = currentProfile ? "Back to profile" : "View profile"
        let byline = PrintAction(caption, label: post.name, detail: action + ". " + (date.text ?? "")) {
            [weak self] in
            if let profile = self as? ProfilePage, profile.id == post.author {
                profile.scroll.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled)
            } else { self?.push(ProfilePage(post.author)) }
        }
        let options = Print.control("More") { [weak self] in self?.postActions(post) }
        options.accessibilityLabel = post.author == cloud.user ? "Edit or delete post" : "Report post or block author"
        options.setContentCompressionResistancePriority(UILayoutPriority(760), for: .horizontal)
        options.setContentHuggingPriority(UILayoutPriority(760), for: .horizontal)
        let row = Print.row([byline, options], gap: 12, equal: false)
        row.alignment = .center
        container.addArrangedSubview(row)
        if !post.photos.isEmpty {
            container.addArrangedSubview(photoSpread(post, expanded: expanded))
            if post.status == "approved" {
                if expanded {
                    container.addArrangedSubview(Print.text("Open a photo or tap a color to start a walk.", size: 15, weight: .semibold))
                }
                let colors = post.colors.map { huntButton(Shade(rgb: $0)) }
                let palette = adaptive(colors, minimum: 88)
                palette.spacing = 4
                container.addArrangedSubview(palette)
            } else {
                container.addArrangedSubview(adaptive(post.colors.map { Print.swatch(Shade(rgb: $0)) }, minimum: 95))
            }
        }
        if !post.caption.isEmpty { container.addArrangedSubview(Print.text(post.caption)) }
        if let video = post.video {
            container.addArrangedSubview(Print.quickLink("Watch clip", art: "FilmRoll", on: .cornflower, compact: true) { [weak self] in
                self?.performWork { [weak self] in
                    guard let self else { return }
                    let url = try await self.cloud.stream(video)
                    self.push(ClipPage(url, post: post))
                }
            })
        }
        if post.status == "approved" {
            let like = Print.control("", action: {})
            var liked = post.liked
            var count = post.likes
            func updateTitle(_ control: UIButton) {
                control.setTitle("\(liked ? "Unlike" : "Like")  \(count)", for: .normal)
                control.backgroundColor = liked ? .petal : .printInk.withAlphaComponent(0.11)
                control.setTitleColor(liked ? .ink : .printInk, for: .normal)
                if liked { control.accessibilityTraits.insert(.selected) }
                else { control.accessibilityTraits.remove(.selected) }
            }
            updateTitle(like)
            like.addAction(UIAction { [weak self, weak like] _ in
                guard let self, let like else { return }
                let desired = !liked
                self.change("like", ["id": post.id.uuidString, "on": desired]) { [weak self, weak like] in
                    guard let like else { return }
                    liked = desired
                    count = max(0, count + (liked ? 1 : -1))
                    updateTitle(like)
                    if !liked, let wall = self as? WallPage, wall.likedOnly { wall.refresh() }
                }
            }, for: .touchUpInside)
            let comments = Print.control("Comments  \(post.replies)") { [weak self] in
                if let detail = self as? DiscussionPage { detail.compose() }
                else { self?.push(DiscussionPage(post.id, showComments: true)) }
            }
            container.addArrangedSubview(adaptive([like, comments], minimum: 132))
        } else if !expanded {
            let state = post.status == "pending" ? "In review" : "Not approved"
            container.addArrangedSubview(Print.text(state, size: 15, weight: .bold))
        }
        return container
    }

    private func postActions(_ post: WallCard) {
        let menu = WalkPage()
        menu.loadViewIfNeeded()
        menu.body.addArrangedSubview(Print.display("Walk options", size: 26))
        @MainActor func option(_ title: String, ink: UIColor = .printInk, _ action: @escaping () -> Void) {
            menu.body.addArrangedSubview(Print.control(title, ink: ink) { [weak menu] in
                menu?.dismiss(animated: true, completion: action)
            })
        }
        if post.author == cloud.user {
            option("Edit caption") { [weak self] in self?.edit(post.id, value: post.caption, post: true) }
            option("Delete post", ink: .removalInk) { [weak self] in
                self?.notice("Delete post?", "Your private book is unchanged.", confirm: "Delete") { [weak self] in
                    self?.change("deletePost", ["id": post.id.uuidString]) { [weak self] in
                        if self is DiscussionPage { self?.pop() } else { self?.refresh() }
                    }
                }
            }
        } else {
            option("View profile") { [weak self] in self?.push(ProfilePage(post.author)) }
            option("Report post") { [weak self] in self?.report(.post(post)) }
            option("Report profile") { [weak self] in self?.report(.profile(post.author, name: post.name)) }
            option("Block photographer", ink: .removalInk) { [weak self] in self?.block(post.author, name: post.name) }
        }
        option("Cancel") {}
        menu.sheetPresentationController?.detents = [.medium(), .large()]
        present(menu, animated: true)
    }

    func edit(_ id: UUID, value: String, post: Bool) {
        let page = WalkPage()
        page.loadViewIfNeeded()
        page.body.addArrangedSubview(Print.display(post ? "Edit caption" : "Edit comment", size: 24))
        if post {
            page.body.addArrangedSubview(Print.text("Saving a new caption returns this walk to review. Other people won’t see it until it’s approved again.", size: 16))
        }
        let field = Print.field(post ? "Caption" : "Comment",value:value)
        page.body.addArrangedSubview(field)
        page.body.addArrangedSubview(Print.button(post ? "Submit edit for review" : "Save comment", orange:true) { [weak self, weak page] in
            page?.performWork { [weak page, weak self] in
                guard let self else { return }
                let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard (post || !text.isEmpty), text.unicodeScalars.count <= 350 else {
                    throw ServiceError(post ? "Use up to 350 characters." : "Write 1 to 350 characters.")
                }
                guard text != value else { page?.dismiss(animated: true); return }
                try await self.cloud.apply(post ? "editPost" : "editComment", ["id": id.uuidString, "text": text])
                page?.dismiss(animated:true) { self.refresh() }
            }
        })
        page.body.addArrangedSubview(Print.control("Cancel") { [weak page] in page?.dismiss(animated:true) })
        present(page,animated:true)
    }
}

final class WallPage: MemberPage {
    private enum Feed: String, CaseIterable { case latest = "Latest", today = "Same hue", following = "Following" }
    private var feed = Feed.latest
    var likedOnly = false
    private var day = ""
    private var cursor: String?
    private var shown = Set<UUID>()
    private var resumeOffset: CGFloat?
    private var loadedPages = 0
    private var loadedCards: [WallCard] = []
    private var lastScope: String?
    private var previousCards: [WallCard] = []
    private var resumePages = 1

    private var welcomeRequest: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        if homeSection == .city {
            for event in [UIApplication.significantTimeChangeNotification, Notification.Name.NSCalendarDayChanged] {
                NotificationCenter.default.addObserver(self, selector: #selector(checkDay), name: event, object: nil)
            }
            NotificationCenter.default.addObserver(self, selector: #selector(showWelcomeIfNeeded),
                                                   name: CityWallet.changed, object: nil)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard homeSection == .city else { return }
        welcomeRequest?.cancel()
        welcomeRequest = Task { [weak self] in
            await Task.yield()
            while !Task.isCancelled, let self, self.view.window != nil {
                if CityWallet.shared.balance == nil { await CityWallet.shared.refresh() }
                guard !Task.isCancelled else { return }
                self.showWelcomeIfNeeded()
                if CityWallet.shared.balance != nil && self.navigationController?.transitionCoordinator == nil { return }
                try? await Task.sleep(for: .seconds(6))
            }
        }
    }

    @objc func showWelcomeIfNeeded() {
        guard homeSection == .city, viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive,
              navigationController?.topViewController === self, presentedViewController == nil,
              navigationController?.presentedViewController == nil, !isBeingDismissed,
              navigationController?.transitionCoordinator == nil, CityWallet.shared.takeWelcome() else { return }
        let page = WelcomeCoinsPage()
        page.onWalk = { [weak self] in
            guard let self, self.cloud.user != nil else { return }
            self.openToday()
        }
        page.sheetPresentationController?.detents = [.large()]
        present(page, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        welcomeRequest?.cancel()
        resumeOffset = scroll.contentOffset.y
        resumePages = max(1, loadedPages)
        loadTask?.cancel()
    }
    private var loadTask: Task<Void, Never>?

    @objc func checkDay() {
        if viewIfLoaded?.window != nil, day != ColorQuest.today().day { refresh() }
    }

    private func socialHeader() {
        let brand = Print.display("Sisi", size: 38)
        let people = Print.quickLink("Find friends", art: "Walker", on: .cornflower, compact: true) { [weak self] in self?.push(PeoplePage(.find)) }
        body.addArrangedSubview(adaptive([brand, Print.trailing(people)], minimum: 136))

        let walk = book.current()
        let shade = walk.quest.target
        let progress: String
        if book.failed { progress = "Reopen My book" }
        else if walk.complete { progress = "3 of 3 saved · View card" }
        else if walk.finds.isEmpty { progress = "Start a three-photo walk" }
        else { progress = "\(walk.finds.count) of 3 saved · Add a photo" }
        let name = Print.display(walk.quest.name, size: 36, color: shade.foreground)
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.7
        name.numberOfLines = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 0 : 1
        let title = Print.column([
            Print.text("TODAY’S COLOR", size: 13, weight: .bold, color: shade.foreground, mono: true),
            name,
            Print.text(shade.hex, size: 16, weight: .bold, color: shade.foreground, mono: true)
        ], gap: 3)
        let artwork: UIView
        if let find = walk.finds.last, let photo = book.preview(find, pixels: 360) {
            let shot = Print.art(photo, ratio: 0.94)
            let print = Print.inset([shot], on: .paper, pad: 5)
            print.directionalLayoutMargins.bottom = 12
            print.layer.cornerRadius = 5
            let width = print.widthAnchor.constraint(equalToConstant: 106)
            width.priority = UILayoutPriority(765)
            width.isActive = true
            artwork = print
        } else {
            artwork = Print.spot("Camera", width: 108)
        }
        let line = Print.row([title, artwork], gap: 10, equal: false)
        line.alignment = .center
        artwork.widthAnchor.constraint(lessThanOrEqualTo: line.widthAnchor, multiplier: 0.35).isActive = true
        let cover = Print.inset([line], on: shade.color, pad: 16)
        let prompt = Print.text(progress, size: 16, weight: .bold, color: .paper)
        let foot = Print.inset([prompt], on: .ink, pad: 12)
        foot.directionalLayoutMargins = .init(top: 11, leading: 16, bottom: 11, trailing: 16)
        let hero = Print.column([cover, foot], gap: 0)
        let open = PrintAction(hero, label: "Today’s color, " + walk.quest.name, detail: shade.hex + ". " + progress) { [weak self] in
            guard let self else { return }
            if self.book.failed { self.push(BookPage()) }
            else if walk.complete && walk.quest.day == ColorQuest.today().day { self.push(CardPage(walk)) }
            else { self.openToday() }
        }
        hero.layer.cornerRadius = 22
        body.addArrangedSubview(open)
        body.setCustomSpacing(15, after: open)
        let heading = Print.display("City wall", size: 26)
        let reload = Print.control("Refresh") { [weak self] in self?.refresh() }
        let row = adaptive([heading, Print.trailing(reload)])
        body.addArrangedSubview(row)
        body.setCustomSpacing(9, after: row)
        let tabs = Feed.allCases.map { item in
            Print.option(item.rawValue, selected: item == feed) { [weak self] in
                guard let self, item != self.feed else { return }
                self.feed = item
                self.refresh()
            }
        }
        body.addArrangedSubview(adaptive(tabs, minimum: 92))
    }

    override func refresh() {
        loadTask?.cancel()
        clear()
        guard cloud.user != nil else { return }
        day = ColorQuest.today().day
        let scope = "\(book.owner):\(day):\(feed.rawValue):\(likedOnly):\(cloud.visibilityRevision)"
        previousCards = lastScope == scope ? loadedCards : []
        lastScope = scope
        loadedCards = []
        if likedOnly { header("Liked walks") }
        else { socialHeader() }
        cursor = nil
        shown.removeAll()
        loadedPages = 0
        let offset = resumeOffset
        resumeOffset = nil
        loadMore(pages: offset == nil ? 1 : resumePages, offset: offset)
    }

    private func emptyFeed() {
        if likedOnly {
            let browse = Print.control("Browse City wall", ink: .ink, fill: .petal) { [weak self] in
                (self?.navigationController as? WalkNavigation)?.select(.city)
            }
            body.addArrangedSubview(emptyState("No liked walks yet",
                "Tap Like on a walk to save it here for later.", art: "InstantPrint", action: browse))
            return
        }
        if feed == .following {
            let find = Print.control("Find photographers", ink: .ink, fill: .cornflower) { [weak self] in
                self?.push(PeoplePage(.find))
            }
            if let guides = followedGuideList() {
                body.addArrangedSubview(guides)
                body.addArrangedSubview(Print.text("New walks from members you follow will appear here.", size: 15))
                body.addArrangedSubview(find)
                return
            }
            body.addArrangedSubview(emptyState("No walks here yet", "New walks from photographers you follow will appear here.",
                                              art: "Walker", layout: .section, action: find))
            return
        }
        let walk = book.current()
        let prompt: String
        if book.failed { prompt = "Reopen My book to continue your walks." }
        else if walk.complete { prompt = "Open today’s finished card to choose what you’d like to share." }
        else { prompt = "Collect three photos in today’s color to make a card you can share." }
        if feed == .latest {
            body.addArrangedSubview(Print.text(prompt, size: 15))
            body.addArrangedSubview(guidePreview([.blue, .market], excluding: [Station.blue.cover, Station.vinyl.cover]))
            body.addArrangedSubview(Print.display("Explore a room", size: 23))
            body.addArrangedSubview(adaptive([stationTile(.blue), stationTile(.vinyl)], minimum: 133))
            body.addArrangedSubview(ProgramPhoto.retryRow(ink: ink))
        } else {
            body.addArrangedSubview(emptyState("No \(walk.quest.name) walks yet", prompt, art: "Bird", layout: .section))
        }
    }

    private func fetchPage() async throws -> [WallCard] {
        var args: [String: Any] = [:]
        if let cursor { args["before"] = cursor }
        if likedOnly || feed == .following {
            args["mode"] = likedOnly ? "liked" : "following"
            return try await cloud.social("feed", args)
        }
        if feed == .today { args["hue"] = ColorQuest.today().name }
        return try await cloud.rpc("wall", args)
    }

    private func loadMore(pages: Int = 1, offset: CGFloat? = nil) {
        loadTask?.cancel()
        let busy = Print.text("Loading walks…", size: 15, weight: .medium)
        body.addArrangedSubview(busy)
        loadTask = Task { [weak self] in
            guard let self else { return }
            defer { busy.removeFromSuperview() }
            do {
                var restore = offset
                var more = false
                for _ in 0..<pages {
                    let page = try await fetchPage()
                    try Task.checkCancellation()
                    previousCards.removeAll()
                    loadedPages += 1
                    if page.isEmpty && shown.isEmpty { emptyFeed() }
                    for post in page where shown.insert(post.id).inserted {
                        loadedCards.append(post)
                        let entry = card(post)
                        body.addArrangedSubview(entry)
                        body.setCustomSpacing(24, after: entry)
                    }
                    cursor = page.last?.id.uuidString
                    more = page.count == 10
                    if let y = restore, !scroll.isTracking, !scroll.isDecelerating {
                        view.layoutIfNeeded()
                        let bottom = max(0, scroll.contentSize.height - scroll.bounds.height)
                        scroll.setContentOffset(CGPoint(x: 0, y: min(bottom, max(0, y))), animated: false)
                        if y <= bottom { restore = nil }
                    } else { restore = nil }
                    if !more || restore == nil { break }
                }
                if more { moreButton("More walks") }
            } catch {
                guard !Task.isCancelled else { return }
                if NetworkPolicy.transient(error), !previousCards.isEmpty, loadedCards.isEmpty {
                    loadedCards = previousCards
                    body.addArrangedSubview(Print.text("Showing earlier walks. Reconnect to refresh.", size:15))
                    body.addArrangedSubview(Print.control("Retry") { [weak self] in self?.refresh() })
                    for item in loadedCards { body.addArrangedSubview(card(item)) }
                } else if !NetworkPolicy.transient(error) || loadedCards.isEmpty {
                    previousCards.removeAll()
                    loadedCards.removeAll()
                    clear()
                    if likedOnly { header("Liked walks") } else { socialHeader() }
                    let retry = Print.control("Try again", ink: .ink, fill: .cornflower) { [weak self] in self?.refresh() }
                    body.addArrangedSubview(emptyState("Couldn’t load walks", "Check your connection and try again.",
                        art: "FilmRoll", layout: likedOnly ? .page : .section, action: retry))
                } else {
                    moreButton("Couldn’t load walks · Retry")
                }
            }
        }
    }

    private func moreButton(_ title: String) {
        let button = Print.control(title, action: {})
        button.addAction(UIAction { [weak self, weak button] _ in
            button?.removeFromSuperview()
            self?.loadMore()
        }, for: .touchUpInside)
        body.addArrangedSubview(button)
    }
}

final class DiscussionPage: MemberPage {
    override var stock: UIColor { .streetPaper }
    let id: UUID
    private let entry = Print.field("Comment on this walk")
    private let counter = Print.text("0 / 350", size: 14, weight: .medium, mono: true)
    private lazy var publish = Print.button("Send comment", orange: true) { [weak self] in self?.submitComment() }
    private var sendingComment = false
    private var commentText: String { (entry.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private var pending = UUID()
    private var load: Task<Void,Never>?
    private var showComments: Bool
    init(_ id: UUID, showComments: Bool = false) {
        self.id = id
        self.showComments = showComments
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder:NSCoder) { return nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        header("Discussion")
        body.addArrangedSubview(Print.text("Opening walk…", size: 15))
        counter.textAlignment = .right
        entry.addAction(UIAction { [weak self] _ in
            self?.pending = UUID()
            self?.updateComposer()
        }, for: .editingChanged)
    }

    override func allowsBackNavigation() -> Bool {
        if sendingComment {
            notice("Sending your comment", "Wait for confirmation before leaving this discussion.")
            return false
        }
        guard !commentText.isEmpty else { return true }
        notice("Discard your comment?", "Your text won’t be saved if you leave this discussion.",
               confirm: "Discard comment") { [weak self] in
            self?.entry.text = ""
            self?.pop()
        }
        return false
    }

    private func updateComposer() {
        let count = commentText.unicodeScalars.count
        counter.text = count > 350 ? "Remove \(count - 350) characters" : "\(count) / 350"
        counter.textColor = count > 350 ? .stock(0xA03028, 0xFFB5AD) : .printInk
        publish.isEnabled = !sendingComment && (1...350).contains(count)
        publish.alpha = publish.isEnabled ? 1 : 0.5
    }

    private func submitComment() {
        guard !working, !sendingComment, let owner = cloud.user else { return }
        let text = commentText
        guard (1...350).contains(text.unicodeScalars.count) else { return }
        let operation = pending
        sendingComment = true
        updateComposer()
        performWork("Posting comment…") { [weak self] in
            guard let self else { return }
            defer {
                self.sendingComment = false
                self.updateComposer()
            }
            guard self.cloud.user == owner else { return }
            do {
                try await self.cloud.apply("comment", ["id": self.id.uuidString, "key": operation.uuidString, "text": text])
            } catch let error where NetworkPolicy.transient(error) {
                guard self.cloud.user == owner, !Task.isCancelled else { return }
                guard let comments: [WallLine] = try? await self.cloud.rpc("comments", ["id": self.id.uuidString]),
                      comments.contains(where: { $0.id == operation && $0.author == owner && $0.body == text }) else {
                    throw ServiceError("Couldn’t confirm your comment. Retry without changing the text to avoid a second copy.")
                }
            }
            guard self.cloud.user == owner else { return }
            if self.pending == operation {
                self.entry.text = ""
                self.pending = UUID()
                self.entry.resignFirstResponder()
            }
            self.showComments = true
            self.refresh()
        }
    }

    func compose() { entry.becomeFirstResponder() }

    override func removeReportedItem(_ target: ReportTarget) -> Bool {
        guard target.kind == "comment" else { return false }
        clear()
        header("Discussion")
        body.addArrangedSubview(Print.text("Refreshing comments…", size: 15))
        showComments = true
        refresh()
        return true
    }

    override func refresh() {
        load?.cancel()
        load = Task { [weak self] in
            guard let self else { return }
            do {
                let posts: [WallCard] = try await cloud.rpc("wall",["id":id.uuidString])
                guard let post = posts.first else { throw ServiceError("That post is no longer visible.") }
                let lines: [WallLine] = post.status == "approved" ? try await cloud.rpc("comments",["id":id.uuidString]) : []
                try Task.checkCancellation()
                let editing = entry.isFirstResponder
                if !sendingComment, let owner = self.cloud.user,
                   lines.contains(where: { [operation = self.pending, text = self.commentText] line in
                       line.id == operation && line.author == owner && line.body == text
                   }) {
                    entry.text = ""
                    pending = UUID()
                }
                clear()
                header(post.status == "approved" ? "Discussion" : "Post status")
                if post.status != "approved" {
                    let waiting = post.status == "pending"
                    let caption = waiting ? "Only you can see this walk while it’s in review." :
                        "This walk wasn’t published. Tap More to edit the caption for another review or delete the post."
                    body.addArrangedSubview(Print.inset([
                        Print.text(waiting ? "In review" : "Not approved", size: 21, weight: .heavy, color: .ink),
                        Print.text(caption, size: 16, color: .ink)
                    ], on: waiting ? .lemonade : .petal))
                    body.addArrangedSubview(Print.control("Refresh status") { [weak self] in self?.refresh() })
                }
                body.addArrangedSubview(card(post))
                guard post.status == "approved" else { return }
                let heading = Print.display("Comments", size: 24)
                body.addArrangedSubview(heading)
                updateComposer()
                body.addArrangedSubview(Print.column([entry, counter], gap: 4))
                body.addArrangedSubview(publish)
                if lines.isEmpty {
                    body.addArrangedSubview(emptyState("Leave the first comment", "Which detail caught your eye?",
                                                      art: "Mailbox", layout: .inline))
                } else if lines.count == 100 {
                    body.addArrangedSubview(Print.text("Showing the latest 100 comments.", size: 15))
                }
                if editing { entry.becomeFirstResponder() }
                for line in lines {
                    let name = Print.text(line.name, size: 17, weight: .bold, color: .ink)
                    let author = PrintAction(Print.column([name, Print.profileBadge()], gap: 4),
                                             label: line.name, detail: "View profile") { [weak self] in
                        self?.push(ProfilePage(line.author))
                    }
                    let message = Print.text(line.body, color: .ink)
                    let comment = Print.inset([author, message], on: .paper, pad: 12, gap: 3)
                    comment.layer.cornerRadius = 15
                    if let stamp = LetterTime.label(line.created) {
                        comment.addArrangedSubview(Print.text(stamp, size: 13, weight: .medium, color: .indigoPrint))
                    }
                    if line.author == cloud.user {
                        comment.addArrangedSubview(adaptive([
                            Print.control("Edit", ink: .ink) { [weak self] in self?.edit(line.id, value: line.body, post: false) },
                            Print.control("Delete", ink: Shade(rgb: 0xA03028).color) { [weak self] in
                                self?.notice("Delete comment?", "This removes your comment from the walk.", confirm: "Delete") { [weak self] in
                                    self?.change("deleteComment", ["id": line.id.uuidString])
                                }
                            }
                        ]))
                    } else if let safety = safetyActions(.comment(line), onPaper: true) {
                        comment.addArrangedSubview(safety)
                    }
                    body.addArrangedSubview(comment)
                }
                if showComments {
                    showComments = false
                    view.layoutIfNeeded()
                    scrollToHeading(heading, animated: false)
                    UIAccessibility.post(notification: .layoutChanged, argument: heading)
                }
            } catch is CancellationError { }
            catch {
                if !Task.isCancelled {
                    clear()
                    header("Discussion")
                    let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in self?.refresh() }
                    body.addArrangedSubview(emptyState("Discussion unavailable", error.localizedDescription,
                                                      art: "Mailbox", action: retry))
                }
            }
        }
    }
}
