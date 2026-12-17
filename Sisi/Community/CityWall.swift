import UIKit

extension WalkPage {
    func photo(_ path: String, in target: UIImageView, pixels: CGFloat = 820) {
        let owner = cloud.user
        Task { [weak target, weak self] in
            guard let self else { return }
            do {
                guard target != nil, owner == self.cloud.user else { return }
                let data = try await self.cloud.photo(path)
                guard let target, owner == self.cloud.user else { return }
                guard let image = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: pixels, height: pixels)),
                      owner == self.cloud.user else { throw ServiceError("Couldn’t open photo.") }
                target.image = image
            } catch {
                target?.accessibilityLabel = "Photo unavailable"
                target?.image = UIImage(named:"Prints")
                target?.contentMode = .scaleAspectFit
            }
        }
    }
}

class MemberPage: MediaPage {
    func refresh() {}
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

    func report(_ kind: String, id: UUID) {
        let page = WalkPage()
        page.loadViewIfNeeded()
        page.body.addArrangedSubview(Print.text("Report \(kind)", size:28, weight:.black))
        for reason in ["Privacy or location", "Harassment", "Stolen work", "Spam", "Unsafe content"] {
            page.body.addArrangedSubview(Print.link(reason) { [weak self, weak page] in
                page?.dismiss(animated:true) {
                    self?.change("report",["kind":kind,"id":id.uuidString,"reason":reason]) { [weak self] in
                        self?.returnAfterModeration()
                    }
                }
            })
        }
        page.body.addArrangedSubview(Print.link("Cancel") { [weak page] in page?.dismiss(animated:true) })
        present(page,animated:true)
    }

    func block(_ id: UUID) {
        notice("Block this person?", "Their posts and conversations will be hidden. You can unblock them in Account.", confirm:"Block") { [weak self] in
            self?.change("block",["id":id.uuidString]) { [weak self] in
                self?.returnAfterModeration()
            }
        }
    }

    private func returnAfterModeration() {
        guard let nav = navigationController else { return }
        if nav.viewControllers.first === self { refresh() }
        else { nav.popToRootViewController(animated: true) }
    }

    func card(_ post: WallCard) -> UIView {
        let expanded = self is DiscussionPage
        let container = Print.column([], gap: 9)
        let author = Print.text(post.name, size: 19, weight: .heavy)
        let place = post.city.isEmpty ? post.hue : post.city + " · " + post.hue
        let date = Print.text(place + "   " + post.day, size: 14, weight: .medium,
                              color: ink.withAlphaComponent(0.78))
        let byline = PrintAction(Print.column([author, date], gap: 3), label: post.name, detail: date.text) {
            [weak self] in
            if let profile = self as? ProfilePage, profile.id == post.author {
                profile.scroll.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled)
            } else { self?.push(ProfilePage(post.author)) }
        }
        let options = Print.link("More") { [weak self] in self?.postActions(post) }
        options.accessibilityLabel = post.author == cloud.user ? "Edit or delete post" : "Report post or block author"
        options.setContentCompressionResistancePriority(UILayoutPriority(760), for: .horizontal)
        options.setContentHuggingPriority(UILayoutPriority(760), for: .horizontal)
        let row = Print.row([byline, options], gap: 12, equal: false)
        row.alignment = .center
        container.addArrangedSubview(row)
        let photos = post.photos.enumerated().map { index, path -> UIView in
            let image = Print.art(nil, ratio: expanded ? 0.78 : 1.21)
            if post.colors.indices.contains(index) { image.backgroundColor = Shade(rgb: post.colors[index]).color }
            photo(path, in: image, pixels: expanded ? 1440 : 480)
            let item = PrintAction(image, label: "\(post.hue), photo \(index + 1)") { [weak self] in
                guard let self else { return }
                if expanded {
                    let page = WalkPage()
                    page.dark = true
                    page.loadViewIfNeeded()
                    page.header(post.hue)
                    let full = Print.art(nil, ratio: 1.26, label: place, fit: true)
                    page.body.addArrangedSubview(full)
                    self.photo(path, in: full, pixels: 2048)
                    self.push(page)
                } else { self.push(DiscussionPage(post.id)) }
            }
            item.accessibilityHint = expanded ? "View full photo" : "Open walk and comments"
            return item
        }
        if !photos.isEmpty {
            container.addArrangedSubview(expanded ? Print.column(photos, gap: 6) : Print.row(photos, gap: 4))
            if post.status == "approved" {
                let colors = post.colors.map { huntButton(Shade(rgb: $0)) }
                container.addArrangedSubview(adaptive(colors, minimum: 95))
            } else {
                container.addArrangedSubview(adaptive(post.colors.map { Print.swatch(Shade(rgb: $0)) }, minimum: 95))
            }
        }
        if !post.caption.isEmpty { container.addArrangedSubview(Print.text(post.caption)) }
        if let video = post.video {
            container.addArrangedSubview(Print.link("Watch clip") { [weak self] in
                self?.performWork { [weak self] in
                    guard let self else { return }
                    let url = try await self.cloud.stream(video)
                    self.push(ClipPage(url, post: post))
                }
            })
        }
        if post.status == "approved" {
            let like = Print.link("", action: {})
            var liked = post.liked
            var count = post.likes
            func updateTitle(_ control: UIButton) {
                control.setTitle("\(liked ? "Unlike" : "Like")  \(count)", for: .normal)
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
            let comments = Print.link("Comments  \(post.replies)") { [weak self] in
                if let detail = self as? DiscussionPage { detail.compose() }
                else { self?.push(DiscussionPage(post.id, showComments: true)) }
            }
            container.addArrangedSubview(adaptive([like, comments], minimum: 135))
        } else {
            let state = post.status == "pending" ? "In review" : "Not approved"
            container.addArrangedSubview(Print.text(state, size: 15, weight: .bold))
        }
        return container
    }

    private func postActions(_ post: WallCard) {
        let menu = WalkPage()
        menu.loadViewIfNeeded()
        menu.body.addArrangedSubview(Print.display("Walk options", size: 26))
        func option(_ title: String, _ action: @escaping () -> Void) {
            menu.body.addArrangedSubview(Print.link(title) { [weak menu] in
                menu?.dismiss(animated: true, completion: action)
            })
        }
        if post.author == cloud.user {
            option("Edit caption") { [weak self] in self?.edit(post.id, value: post.caption, post: true) }
            option("Delete post") { [weak self] in
                self?.notice("Delete post?", "Your private book is unchanged.", confirm: "Delete") { [weak self] in
                    self?.change("deletePost", ["id": post.id.uuidString]) { [weak self] in
                        if self is DiscussionPage { self?.pop() } else { self?.refresh() }
                    }
                }
            }
        } else {
            option("View profile") { [weak self] in self?.push(ProfilePage(post.author)) }
            option("Report post") { [weak self] in self?.report("post", id: post.id) }
            option("Block photographer") { [weak self] in self?.block(post.author) }
        }
        option("Cancel") {}
        menu.sheetPresentationController?.detents = [.medium(), .large()]
        present(menu, animated: true)
    }

    func edit(_ id: UUID, value: String, post: Bool) {
        let page = WalkPage()
        page.loadViewIfNeeded()
        let field = Print.field(post ? "Caption" : "Comment",value:value)
        page.body.addArrangedSubview(field)
        page.body.addArrangedSubview(Print.button(post ? "Submit edit for review" : "Save comment", orange:true) { [weak self, weak page] in
            page?.performWork { [weak page, weak self] in
                guard let self else { return }
                let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard (post || !text.isEmpty), text.unicodeScalars.count <= 350 else {
                    throw ServiceError(post ? "Use up to 350 characters." : "Write 1 to 350 characters.")
                }
                try await self.cloud.apply(post ? "editPost" : "editComment", ["id": id.uuidString, "text": text])
                page?.dismiss(animated:true) { self.refresh() }
            }
        })
        page.body.addArrangedSubview(Print.link("Cancel") { [weak page] in page?.dismiss(animated:true) })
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
    private var resumePages = 1

    private var welcomeRequest: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        if homeSection == .city {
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

    func checkDay() {
        if day != ColorQuest.today().day { refresh() }
    }

    private func socialHeader() {
        let brand = Print.display("Sisi", size: 38)
        let people = Print.link("Find friends") { [weak self] in self?.push(PeoplePage(.find)) }
        people.contentHorizontalAlignment = .right
        body.addArrangedSubview(adaptive([brand, people], minimum: 128))

        let walk = book.current()
        let shade = walk.quest.target
        let step = walk.complete ? "View your card" : walk.finds.isEmpty ? "Start a walk" : "Continue walking"
        let progress = book.failed ? "Open your book" : "\(step)   ·   \(walk.finds.count)/3"
        let title = Print.column([
            Print.text("TODAY’S COLOR", size: 12, weight: .bold, color: shade.foreground, mono: true),
            Print.display(walk.quest.name, size: 32, color: shade.foreground),
            Print.text(progress, size: 16, weight: .semibold, color: shade.foreground)
        ], gap: 5)
        let art = Print.sideBySide(title, art: walk.complete ? "Prints" : "Camera", width: 96)
        let hero = Print.inset([art], on: shade.color, pad: 18)
        let open = PrintAction(hero, label: "Today’s color, " + walk.quest.name, detail: progress) { [weak self] in
            if walk.complete { self?.push(CardPage(walk)) } else { self?.openToday() }
        }
        hero.layer.cornerRadius = 22
        body.addArrangedSubview(open)
        body.setCustomSpacing(23, after: open)
        let heading = Print.display("City wall", size: 26)
        let reload = Print.link("Refresh") { [weak self] in self?.refresh() }
        reload.contentHorizontalAlignment = .right
        let row = adaptive([heading, reload])
        body.addArrangedSubview(row)
        body.setCustomSpacing(5, after: row)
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
        let message: String
        if likedOnly { message = "Walks you like will appear here." }
        else if feed == .following { message = "Follow a photographer to see their new walks here." }
        else if feed == .today { message = "No walks in \(ColorQuest.today().name) yet. Share your take on today’s color." }
        else { message = "Three photos make a walk. Share yours with the city." }
        let line = Print.text(message, size: 17, weight: .medium)
        line.textAlignment = .center
        if !likedOnly && feed == .latest {
            let scene = Print.panorama("CityPrints")
            scene.layer.cornerRadius = 16
            body.addArrangedSubview(scene)
        }
        body.addArrangedSubview(line)
        if likedOnly { return }
        if feed == .following {
            body.addArrangedSubview(Print.link("Find friends") { [weak self] in self?.push(PeoplePage(.find)) })
        } else {
            body.addArrangedSubview(Print.link("Open my book") { [weak self] in self?.push(BookPage()) })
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
                    loadedPages += 1
                    if page.isEmpty && shown.isEmpty { emptyFeed() }
                    for post in page where shown.insert(post.id).inserted {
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
                moreButton("Couldn’t load walks · Retry")
            }
        }
    }

    private func moreButton(_ title: String) {
        let button = Print.link(title, action: {})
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
        entry.addAction(UIAction { [weak self] _ in self?.pending = UUID() }, for:.editingChanged)
    }
    func compose() { entry.becomeFirstResponder() }
    override func refresh() {
        load?.cancel()
        load = Task { [weak self] in
            guard let self else { return }
            do {
                let posts: [WallCard] = try await cloud.rpc("wall",["id":id.uuidString])
                guard let post = posts.first else { throw ServiceError("That post is no longer visible.") }
                let lines: [WallLine] = post.status == "approved" ? try await cloud.rpc("comments",["id":id.uuidString]) : []
                try Task.checkCancellation()
                clear()
                header("Discussion")
                body.addArrangedSubview(card(post))
                guard post.status == "approved" else { return }
                let heading = Print.display("Comments", size: 24)
                body.addArrangedSubview(heading)
                body.addArrangedSubview(entry)
                body.addArrangedSubview(Print.button("Send comment", orange:true) { [weak self] in
                    guard let self, let text = self.entry.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !text.isEmpty, text.unicodeScalars.count <= 350 else {
                        self?.notice("Check your comment", "Write between 1 and 350 characters.")
                        return
                    }
                    let key = self.pending
                    self.change("comment",["id":self.id.uuidString,"key":key.uuidString,"text":text]) { [weak self] in
                        if self?.pending == key {
                            self?.entry.text = ""
                            self?.pending = UUID()
                            self?.showComments = true
                        }
                        self?.refresh()
                    }
                })
                for line in lines {
                    let author = Print.link(line.name, ink: .ink) { [weak self] in self?.push(ProfilePage(line.author)) }
                    author.contentHorizontalAlignment = .left
                    let message = Print.text(line.body, color: .ink)
                    let comment = Print.inset([author, message], on: .paper, pad: 12, gap: 3)
                    comment.layer.cornerRadius = 15
                    if line.author == cloud.user {
                        comment.addArrangedSubview(adaptive([
                            Print.link("Edit", ink: .ink) { [weak self] in self?.edit(line.id, value: line.body, post: false) },
                            Print.link("Delete", ink: .ink) { [weak self] in
                                self?.notice("Delete comment?", "This removes your comment from the walk.", confirm: "Delete") { [weak self] in
                                    self?.change("deleteComment", ["id": line.id.uuidString])
                                }
                            }
                        ]))
                    } else {
                        let report = Print.link("Report comment", ink: .ink) { [weak self] in
                            self?.report("comment", id: line.id)
                        }
                        report.contentHorizontalAlignment = .right
                        comment.addArrangedSubview(report)
                    }
                    body.addArrangedSubview(comment)
                }
                if showComments {
                    showComments = false
                    view.layoutIfNeeded()
                    let y = heading.convert(heading.bounds, to: scroll).minY
                    let bottom = scroll.contentSize.height - scroll.bounds.height
                    scroll.setContentOffset(CGPoint(x: 0, y: max(0, min(y - 12, bottom))), animated: false)
                    UIAccessibility.post(notification: .layoutChanged, argument: heading)
                }
            } catch is CancellationError { }
            catch {
                if !Task.isCancelled {
                    clear()
                    header("Discussion")
                    body.addArrangedSubview(Print.text(error.localizedDescription))
                    body.addArrangedSubview(Print.link("Retry") { [weak self] in self?.refresh() })
                }
            }
        }
    }
}
