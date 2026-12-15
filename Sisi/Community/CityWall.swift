import UIKit

class MemberPage: MediaPage {
    func photo(_ path: String, in target: UIImageView) {
        let owner = cloud.user
        Task { [weak target, weak self] in
            guard let self else { return }
            do {
                let data = try await self.cloud.photo(path)
                guard let target, owner == self.cloud.user else { return }
                target.image = await UIImage(data:data)?.byPreparingThumbnail(ofSize:CGSize(width:820,height:820))
            } catch {
                target?.accessibilityLabel = "Photo unavailable"
                target?.image = UIImage(named:"Prints")
                target?.contentMode = .scaleAspectFit
            }
        }
    }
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
                        self?.navigationController?.popToRootViewController(animated:true)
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
                self?.navigationController?.popToRootViewController(animated:true)
            }
        }
    }

    func card(_ post: WallCard) -> UIView {
        let container = Print.column([],gap:8)
        let author = Print.display(post.name, size: 23)
        let caption = post.city.isEmpty ? post.hue : post.city + " · " + post.hue
        let date = Print.text(caption + "   " + post.day, size: 14, weight: .medium)
        let byline = PrintAction(Print.column([author, date], gap: 3), label: post.name, detail: date.text) {
            [weak self] in self?.push(ProfilePage(post.author))
        }
        byline.accessibilityHint = "Open photographer profile"
        if post.author != cloud.user {
            let chat = Print.link("Chat") { [weak self] in self?.push(ChatPage(post.author, post.name)) }
            chat.setContentHuggingPriority(.required, for: .horizontal)
            chat.accessibilityLabel = "Chat with " + post.name
            container.addArrangedSubview(Print.row([byline, chat], gap: 12, equal: false))
        } else { container.addArrangedSubview(byline) }
        var shots = [UIView]()
        for (idx, path) in post.photos.enumerated() {
            let image = Print.art(nil, ratio:idx == 2 ? 0.66 : 1, label:"\(post.hue), photo \(idx+1)")
            if post.colors.indices.contains(idx) { image.backgroundColor = Shade(rgb:post.colors[idx]).color }
            photo(path,in:image)
            shots.append(image)
        }
        if shots.count == 3 {
            container.addArrangedSubview(shots.removeLast())
            container.addArrangedSubview(Print.row(shots, gap:5))
            if post.status == "approved" {
                container.addArrangedSubview(Print.text("Tap a color to hunt it in your city.", size: 15, weight: .bold))
                container.addArrangedSubview(adaptive(post.colors.map { huntButton(Shade(rgb: $0)) }))
            } else {
                container.addArrangedSubview(adaptive(post.colors.map { Print.swatch(Shade(rgb:$0)) }))
            }
        }
        if let video = post.video {
            container.addArrangedSubview(Print.button("Watch walk",orange:true) { [weak self] in
                self?.performWork { [weak self] in
                    guard let self else { return }
                    let url = try await self.cloud.stream(video)
                    self.push(ClipPage(url, post:post))
                }
            })
        }
        if !post.caption.isEmpty { container.addArrangedSubview(Print.text(post.caption)) }
        if post.status == "approved" {
            container.addArrangedSubview(adaptive([
                Print.link("\(post.liked ? "Unlike" : "Like") \(post.likes)") { [weak self] in
                    self?.change("like",["id":post.id.uuidString,"on":!post.liked])
                },
                Print.link("Comments \(post.replies)") { [weak self] in
                    if let detail = self as? DiscussionPage { detail.compose() }
                    else { self?.push(DiscussionPage(post.id)) }
                }
            ]))
        } else { container.addArrangedSubview(Print.text(post.status.capitalized, weight:.bold)) }
        if post.author == cloud.user {
            container.addArrangedSubview(adaptive([
                Print.link("Edit caption") { [weak self] in self?.edit(post.id, value:post.caption, post:true) },
                Print.link("Delete post") { [weak self] in
                    self?.notice("Delete post?", "Your private book is unchanged.", confirm:"Delete") {
                        self?.change("deletePost",["id":post.id.uuidString]) { [weak self] in
                            if self is DiscussionPage { self?.pop() } else { self?.refresh() }
                        }
                    }
                }
            ]))
        } else {
            container.addArrangedSubview(adaptive([
                Print.link("Report") { [weak self] in self?.report("post",id:post.id) },
                Print.link("Block") { [weak self] in self?.block(post.author) }
            ]))
        }
        return container
    }

    func edit(_ id: UUID, value: String, post: Bool) {
        let page = WalkPage()
        page.loadViewIfNeeded()
        let field = Print.field(post ? "Caption" : "Comment",value:value)
        page.body.addArrangedSubview(field)
        page.body.addArrangedSubview(Print.button(post ? "Submit edit for review" : "Save comment", orange:true) { [weak self, weak page] in
            page?.performWork { [weak page, weak self] in
                guard let self else { return }
                try await self.cloud.apply(post ? "editPost" : "editComment",["id":id.uuidString,"text":field.text ?? ""])
                page?.dismiss(animated:true) { self.refresh() }
            }
        })
        page.body.addArrangedSubview(Print.link("Cancel") { [weak page] in page?.dismiss(animated:true) })
        present(page,animated:true)
    }
}

final class WallPage: MemberPage {
    override var stock: UIColor { .streetPaper }
    private var day = ""
    private var sameHue = false
    private var cursor: String?
    private var cards: [WallCard] = []
    func checkDay() {
        if day != ColorQuest.today().day { refresh() }
    }

    private func socialHeader() {
        let brand = Print.display("Sisi", size: 37)
        let messages = Print.link("Inbox") { [weak self] in self?.openMessages() }
        let account = Print.link(cloud.user == nil ? "Sign in" : "Me") { [weak self] in self?.push(AccountPage()) }
        let mast = Print.row([brand, messages, account])
        mast.alignment = .center
        body.addArrangedSubview(mast)
        let today = ColorQuest.today()
        let label = Print.text("Today’s walk · " + today.name, size: 17, weight: .heavy, color: today.target.foreground)
        let title = Print.sideBySide(label, art: "Camera", width: 43)
        body.addArrangedSubview(PrintAction(Print.inset([title], on: today.target.color, pad: 9),
                                           label: "Today’s walk, " + today.name) { [weak self] in self?.openToday() })
        let rooms = Print.display("Rooms", size: 25)
        let all = Print.link("See all") { [weak self] in self?.push(StationsPage()) }
        all.accessibilityLabel = "See all rooms"
        all.contentHorizontalAlignment = .right
        let heading = Print.row([rooms, all])
        heading.alignment = .center
        body.addArrangedSubview(heading)
        body.setCustomSpacing(5, after: heading)
        let alternate = Calendar.current.component(.day, from: Date()).isMultiple(of: 2)
        body.addArrangedSubview(adaptive([
            stationTile(alternate ? .market : .blue, compact: true),
            stationTile(alternate ? .rain : .vinyl, compact: true)
        ]))
        let wall = Print.display("City wall", size: 27)
        let book = Print.link("My book") { [weak self] in self?.push(BookPage()) }
        book.contentHorizontalAlignment = .right
        let actions = Print.row([wall, book])
        actions.alignment = .center
        body.addArrangedSubview(actions)
        body.setCustomSpacing(7, after: actions)
    }

    override func refresh() {
        loadTask?.cancel()
        clear()
        day = ColorQuest.today().day
        socialHeader()
        guard cloud.user != nil else {
            body.addArrangedSubview(Print.text(cloud.configured ? "Follow photographers, swap colors and chat about the places you find." : Cloud.offline))
            if cloud.configured { body.addArrangedSubview(Print.button("Sign in",orange:true) { [weak self] in self?.push(AccountPage()) }) }
            body.addArrangedSubview(Print.link("Explore & play") { [weak self] in self?.push(ExplorePage()) })
            body.addArrangedSubview(Print.panorama("CityPrints"))
            return
        }
        let modes = [ColorQuest.today().name, "All colors"].enumerated().map { i, title in
            Print.option(title, selected: sameHue == (i == 0)) { [weak self] in
                guard let self, self.sameHue != (i == 0) else { return }
                self.sameHue = i == 0
                self.refresh()
            }
        }
        body.addArrangedSubview(adaptive(modes))
        body.addArrangedSubview(adaptive([
            Print.link("Refresh") { [weak self] in self?.refresh() },
            Print.link("Explore & play") { [weak self] in self?.push(ExplorePage()) }
        ]))
        cursor = nil
        cards = []
        loadMore()
    }

    private var loadTask: Task<Void,Never>?
    private func loadMore() {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            let busy = Print.text("Loading walks…")
            body.addArrangedSubview(busy)
            defer { busy.removeFromSuperview() }
            do {
                var args: [String:Any] = [:]
                if sameHue { args["hue"] = ColorQuest.today().name }
                if let cursor { args["before"] = cursor }
                let page: [WallCard] = try await cloud.rpc("wall",args)
                guard !Task.isCancelled else { return }
                if page.isEmpty && cards.isEmpty {
                    body.addArrangedSubview(Print.panorama("CityPrints"))
                    body.addArrangedSubview(Print.text("No walks here yet. Complete a color card in My book to post the first one."))
                    body.addArrangedSubview(Print.button("My book", orange: true) { [weak self] in self?.push(BookPage()) })
                }
                for post in page where !cards.contains(where: { $0.id == post.id }) {
                    cards.append(post)
                    let entry = card(post)
                    body.addArrangedSubview(entry)
                    body.setCustomSpacing(36, after: entry)
                }
                cursor = page.last?.id.uuidString
                if page.count == 10 {
                    let more = Print.link("More walks") { [weak self] in self?.more() }
                    body.addArrangedSubview(more)
                }
            } catch {
                if !Task.isCancelled { body.addArrangedSubview(Print.text(error.localizedDescription)) }
            }
        }
    }
    private func more() { body.arrangedSubviews.last?.removeFromSuperview(); loadMore() }
}

final class DiscussionPage: MemberPage {
    override var stock: UIColor { .streetPaper }
    let id: UUID
    private let entry = Print.field("Comment on this walk")
    private var pending = UUID()
    private var load: Task<Void,Never>?
    init(_ id: UUID) { self.id = id; super.init(nibName:nil,bundle:nil) }
    required init?(coder:NSCoder) { return nil }
    override func viewDidLoad() {
        super.viewDidLoad()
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
                body.addArrangedSubview(entry)
                body.addArrangedSubview(Print.button("Send comment", orange:true) { [weak self] in
                    guard let self, let text = self.entry.text, !text.isEmpty else { return }
                    let key = self.pending
                    self.change("comment",["id":self.id.uuidString,"key":key.uuidString,"text":text]) { [weak self] in
                        if self?.pending == key {
                            self?.entry.text = ""
                            self?.pending = UUID()
                        }
                        self?.refresh()
                    }
                })
                for line in lines {
                    body.addArrangedSubview(Print.link(line.name) { [weak self] in self?.push(ProfilePage(line.author)) })
                    body.addArrangedSubview(Print.text(line.body))
                    if line.author == cloud.user {
                        body.addArrangedSubview(adaptive([
                            Print.link("Edit") { [weak self] in self?.edit(line.id,value:line.body,post:false) },
                            Print.link("Delete") { [weak self] in self?.change("deleteComment",["id":line.id.uuidString]) }
                        ]))
                    } else {
                        body.addArrangedSubview(Print.link("Report comment") { [weak self] in self?.report("comment",id:line.id) })
                    }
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
