import UIKit

extension UUID {
    var friendCode: String {
        String(uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
    }
}

extension WalkPage {
    func identity(_ person: Photographer, note: String, size: CGFloat = 54) -> UIView {
        let image = Print.art(UIImage(named: "Walker"), ratio: 1, fit: true)
        image.widthAnchor.constraint(equalToConstant: size).isActive = true
        image.layer.cornerRadius = size / 2
        image.backgroundColor = .lemonade
        if let path = person.avatar {
            image.contentMode = .scaleAspectFill
            photo(path, in: image, pixels: 300)
        }
        let name = Print.text(person.name, size: size > 60 ? 23 : 18, weight: .heavy, color: .ink)
        let subtitle = Print.text(note, size: 14, weight: .medium, color: .ink)
        let row = Print.row([image, Print.column([name, subtitle], gap: 4)], gap: 12, equal: false)
        row.alignment = .center
        return row
    }
}

final class PeoplePage: MemberPage {
    enum ListKind: String { case friends, following, followers, find }
    private let kind: ListKind
    private let invite: SocialInvite?
    weak var radio: StationPage?
    private var request: Task<Void, Never>?
    private let query = Print.field("Full name or friend code")
    private let results = Print.column([], gap: 10)
    private var searched = ""

    init(_ kind: ListKind, invite: SocialInvite? = nil) {
        self.kind = kind
        self.invite = invite
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header(kind == .find ? "Find friends" : kind.rawValue.capitalized)
        if let stop = radio?.stopControl() { body.addArrangedSubview(stop) }
        if let invite { body.addArrangedSubview(invite.heading()) }
        if kind == .find {
            query.returnKeyType = .search
            query.autocorrectionType = .no
            query.autocapitalizationType = .none
            query.addAction(UIAction { [weak self] _ in self?.search() }, for: .editingDidEndOnExit)
            body.addArrangedSubview(query)
            body.addArrangedSubview(Print.button("Search") { [weak self] in self?.search() })
            if let code = cloud.user?.friendCode {
                body.addArrangedSubview(Print.link("Copy my code · " + code) { [weak self] in
                    UIPasteboard.general.string = code
                    self?.notice("Code copied", "Share it with a friend so they can find you in Sisi.")
                })
            }
        } else if kind == .friends {
            body.addArrangedSubview(Print.text("Pick a friend to start a conversation.", size: 15))
        }
        body.addArrangedSubview(results)
    }

    private func search() {
        let text = (query.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard (2...40).contains(text.unicodeScalars.count) else {
            notice("Find a friend", "Enter their 12-character code or full display name of at least two characters.")
            return
        }
        query.resignFirstResponder()
        searched = text
        refresh()
    }

    override func refresh() {
        guard kind != .find || !searched.isEmpty else { return }
        results.arrangedSubviews.forEach { $0.removeFromSuperview() }
        loadPeople(after: nil)
    }

    private func loadPeople(after cursor: UUID?) {
        request?.cancel()
        let loading = Print.text("Looking for people…", size: 15)
        results.addArrangedSubview(loading)
        request = Task { [weak self] in
            guard let self else { return }
            defer { loading.removeFromSuperview() }
            do {
                var args = ["mode": kind.rawValue]
                if kind == .find { args["query"] = searched }
                if let cursor { args["after"] = cursor.uuidString }
                let people: [Photographer] = try await cloud.social("people", args)
                try Task.checkCancellation()
                if cursor == nil && people.isEmpty {
                    let message: String
                    switch kind {
                    case .friends: message = "Follow each other to start a conversation."
                    case .following: message = "Photographers you follow will appear here."
                    case .followers: message = "People who follow you will appear here."
                    case .find: message = "No match. Check the full name or ask your friend for their code."
                    }
                    results.addArrangedSubview(Print.sideBySide(Print.text(message), art: "Bird", width: 80))
                    if kind != .find {
                        results.addArrangedSubview(Print.link("Find friends") { [weak self] in
                            self?.radio?.stopRadio()
                            self?.push(PeoplePage(.find))
                        })
                    }
                }
                for person in people {
                    let relation = person.following && person.follows ? "Friends" :
                        person.following ? "Following" : person.follows ? "Follows you" : "View profile"
                    let note = (kind == .friends ? "Message" : relation) + " · " + person.id.friendCode
                    let row = Print.inset([identity(person, note: note)], on: .paper, pad: 11)
                    row.backgroundColor = .stock(0xFFFDF7, 0xF1ECDF)
                    results.addArrangedSubview(PrintAction(row, label: person.name, detail: note) { [weak self] in
                        guard let self else { return }
                        if self.kind == .friends {
                            let chat = ChatPage(person.id, person.name, invite: self.invite)
                            chat.radio = self.radio
                            self.push(chat)
                        } else { self.push(ProfilePage(person.id)) }
                    })
                }
                if people.count == 20 { more("More people", after: people.last?.id) }
            } catch {
                if !Task.isCancelled { more("Retry", after: cursor) }
            }
        }
    }

    private func more(_ label: String, after cursor: UUID?) {
        let item = Print.link(label, action: {})
        item.addAction(UIAction { [weak self, weak item] _ in
            item?.removeFromSuperview()
            self?.loadPeople(after: cursor)
        }, for: .touchUpInside)
        results.addArrangedSubview(item)
    }
}

final class ProfilePage: MemberPage {
    override var stock: UIColor { .streetPaper }
    let id: UUID
    private var load: Task<Void, Never>?
    private var nameDraft: String?
    private var editingProfile = false

    init(_ id: UUID) { self.id = id; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { return nil }

    override func refresh() {
        load?.cancel()
        clear()
        header(id == cloud.user ? "My profile" : "Profile")
        let busy = Print.text("Opening profile…", size: 15)
        body.addArrangedSubview(busy)
        load = Task { [weak self] in
            guard let self else { return }
            defer { busy.removeFromSuperview() }
            do {
                let person: Photographer = try await cloud.rpc("person", ["id": id.uuidString])
                try Task.checkCancellation()
                let note = "Friend code · " + person.id.friendCode
                let face = Print.inset([identity(person, note: note, size: 72)], on: .paper)
                face.layer.cornerRadius = 18
                body.addArrangedSubview(face)
                if person.id == cloud.user { editProfile(person) }
                else { relationship(person) }
                body.addArrangedSubview(Print.display("Color walks", size: 24))
                loadPosts(before: nil)
            } catch {
                guard !Task.isCancelled else { return }
                body.addArrangedSubview(Print.text(error.localizedDescription))
                body.addArrangedSubview(Print.link("Try again") { [weak self] in self?.refresh() })
            }
        }
    }

    private func editProfile(_ person: Photographer) {
        body.addArrangedSubview(adaptive([
            Print.link(editingProfile ? "Cancel" : "Edit profile") { [weak self] in
                self?.editingProfile.toggle()
                self?.nameDraft = nil
                self?.refresh()
            },
            Print.link("Copy my code") { [weak self] in
                UIPasteboard.general.string = person.id.friendCode
                self?.notice("Code copied", "Your friends can use this code in Find friends.")
            }
        ]))
        guard editingProfile else { return }
        let field = Print.field("Display name", value: nameDraft ?? person.name)
        field.addAction(UIAction { [weak self, weak field] _ in self?.nameDraft = field?.text }, for: .editingChanged)
        body.addArrangedSubview(field)
        body.addArrangedSubview(Print.button("Save name") { [weak self] in
            let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...40).contains(text.unicodeScalars.count) else {
                self?.notice("Check your name", "Use 1 to 40 characters.")
                return
            }
            self?.change("name", ["text": text]) { [weak self] in
                self?.nameDraft = nil
                self?.editingProfile = false
                self?.refresh()
            }
        })
        let use: (Data) -> Void = { [weak self] data in self?.avatar(data) }
        body.addArrangedSubview(adaptive([
            Print.link("Take portrait") { [weak self] in self?.camera(photo: use) },
            Print.link("Choose portrait") { [weak self] in self?.library(photo: use) }
        ]))
    }

    private func relationship(_ person: Photographer) {
        let friends = person.following && person.follows
        let title = person.following ? "Unfollow" : person.follows ? "Follow back" : "Follow"
        let update: () -> Void = { [weak self] in
            self?.change("follow", ["id": person.id.uuidString, "on": !person.following])
        }
        if friends {
            body.addArrangedSubview(Print.button("Message", orange: true) { [weak self] in
                self?.push(ChatPage(person.id, person.name))
            })
            body.addArrangedSubview(callButtons(for: person.id))
        } else {
            let hint = person.following ? "Following · Chat opens when they follow you back." :
                "Follow each other to exchange messages and invitations."
            body.addArrangedSubview(Print.text(hint, size: 15))
        }
        if !person.following {
            body.addArrangedSubview(Print.button(title, orange: true, action: update))
        }
        var options = [
            Print.link("Report") { [weak self] in self?.report("profile", id: person.id) },
            Print.link("Block") { [weak self] in self?.block(person.id) }
        ]
        if person.following { options.insert(Print.link(title, action: update), at: 0) }
        body.addArrangedSubview(adaptive(options, minimum: 96))
    }

    private func loadPosts(before cursor: UUID?) {
        let more = Print.link("Loading walks…", action: {})
        more.isEnabled = false
        body.addArrangedSubview(more)
        load = Task { [weak self, weak more] in
            guard let self, let more else { return }
            do {
                var args = ["author": id.uuidString]
                if let cursor { args["before"] = cursor.uuidString }
                let posts: [WallCard] = try await cloud.rpc("wall", args)
                try Task.checkCancellation()
                more.removeFromSuperview()
                if posts.isEmpty && cursor == nil {
                    body.addArrangedSubview(Print.sideBySide(Print.text("No color cards yet."), art: "FilmRoll"))
                }
                for post in posts { body.addArrangedSubview(card(post)) }
                guard posts.count == 10 else { return }
                more.setTitle("More walks", for: .normal)
                body.addArrangedSubview(more)
                more.isEnabled = true
                more.addAction(UIAction { [weak self, weak more] _ in
                    more?.removeFromSuperview()
                    self?.loadPosts(before: posts.last?.id)
                }, for: .touchUpInside)
            } catch {
                guard !Task.isCancelled else { return }
                more.setTitle("Retry walks", for: .normal)
                more.isEnabled = true
                more.addAction(UIAction { [weak self, weak more] _ in
                    more?.removeFromSuperview()
                    self?.loadPosts(before: cursor)
                }, for: .touchUpInside)
            }
        }
    }

    private func avatar(_ data: Data) {
        notice("Submit this portrait?", "It will be uploaded for review and shown to other members only after approval.", confirm:"Submit portrait") { [weak self] in
            self?.performWork { [weak self] in
                guard let self, self.cloud.user == self.id else { return }
                let sample = try await ColorSample.read(data)
                let path = self.id.uuidString.lowercased() + "/portrait/" + UUID().uuidString.lowercased() + ".jpg"
                try await self.cloud.upload(sample.jpeg,path:path)
                try await self.cloud.apply("portrait",["path":path])
                self.notice("Submitted", "Your new portrait is awaiting review.")
            }
        }
    }
}

final class BlockedPage: MemberPage {
    private var request: Task<Void, Never>?
    override func refresh() {
        clear()
        header("Blocked people")
        body.addArrangedSubview(Print.link("Refresh") { [weak self] in self?.refresh() })
        request?.cancel()
        request = Task { [weak self] in
            guard let self else { return }
            do {
                let rows: [Photographer] = try await cloud.rpc("blocked")
                try Task.checkCancellation()
                if rows.isEmpty { body.addArrangedSubview(Print.text("No one is blocked.")) }
                for p in rows {
                    body.addArrangedSubview(Print.link("Unblock " + p.name) { [weak self] in
                        self?.change("unblock",["id":p.id.uuidString])
                    })
                }
            } catch {
                if !Task.isCancelled { notice("Couldn’t retrieve block list", error.localizedDescription) }
            }
        }
    }
}

final class InboxPage: MemberPage {
    private let invite: SocialInvite?
    private var request: Task<Void, Never>?
    weak var radio: StationPage?
    init(invite: SocialInvite? = nil) {
        self.invite = invite
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }
    override var stock: UIColor { .streetPaper }

    override func refresh() {
        request?.cancel()
        clear()
        header(invite == nil ? "Messages" : "Invite a friend")
        if let stop = radio?.stopControl() { body.addArrangedSubview(stop) }
        if let invite {
            body.addArrangedSubview(invite.heading())
            body.addArrangedSubview(Print.text("Choose a friend, then review your invitation before sending.", size: 15))
            body.addArrangedSubview(Print.link("Copy invitation") { [weak self] in
                UIPasteboard.general.string = invite.invitation
                self?.notice("Invitation copied", invite.invitation)
            })
        }
        let friends = Print.shortcut(invite == nil ? "New chat" : "Choose friend", art: "Mailbox", on: .lemonade) { [weak self] in
            guard let self else { return }
            let people = PeoplePage(.friends, invite: self.invite)
            people.radio = self.radio
            self.push(people)
        }
        if invite == nil {
            body.addArrangedSubview(adaptive([
                friends, Print.shortcut("Find friends", art: "Walker", on: .cornflower) { [weak self] in
                    self?.push(PeoplePage(.find))
                }
            ]))
        } else { body.addArrangedSubview(friends) }
        let title = Print.display("Recent", size: 23)
        let refresh = Print.link("Refresh") { [weak self] in self?.refresh() }
        refresh.contentHorizontalAlignment = .right
        let line = adaptive([title, refresh])
        body.addArrangedSubview(line)
        body.setCustomSpacing(5, after: line)
        let loading = Print.text("Checking messages…", size: 15)
        body.addArrangedSubview(loading)
        request = Task { [weak self] in
            guard let self else { return }
            defer { loading.removeFromSuperview() }
            do {
                let threads: [Conversation] = try await cloud.rpc("inbox")
                try Task.checkCancellation()
                if threads.isEmpty {
                    let text = Print.text("No conversations yet. Follow each other to start a chat.", size: 16)
                    body.addArrangedSubview(Print.sideBySide(text, art: "Bird", width: 82))
                }
                for item in threads {
                    let label = item.unread > 0 ? "\(item.name) · \(item.unread) unread" : item.name
                    let name = Print.text(label, size: 18, weight: .heavy, color: .ink)
                    let message = Print.text(item.body, size: 16, color: .ink)
                    message.numberOfLines = 2
                    message.lineBreakMode = .byTruncatingTail
                    let letter = Print.inset([name, message], on: item.unread > 0 ? .lemonade : .paper)
                    body.addArrangedSubview(PrintAction(letter, label: label, detail: item.body) { [weak self] in
                        guard let self else { return }
                        let chat = ChatPage(item.user_id, item.name, invite: self.invite)
                        chat.radio = self.radio
                        self.push(chat)
                    })
                }
            } catch {
                if !Task.isCancelled { body.addArrangedSubview(Print.text(error.localizedDescription)) }
            }
        }
    }
}

final class ChatPage: MemberPage {
    override var stock: UIColor { .streetPaper }
    private let id: UUID
    private let name: String
    private let music = Print.column([], gap: 0)
    private let draft = Print.field("Message")
    private let history = Print.column([])
    private let status = Print.text("",size:15,weight:.bold)
    private var sentMessage = false
    private lazy var sendControl = Print.link("Send", ink: .ink) { [weak self] in self?.send() }
    private var thread: [WallLine] = []
    private var key = UUID()
    private var updates: Task<Void,Never>?
    private let owner: String
    private let invite: SocialInvite?
    weak var radio: StationPage?
    private var draftFile: URL {
        URL.applicationSupportDirectory.appending(path: "Walks-v1/\(owner)/\(id).draft")
    }
    init(_ id: UUID, _ name: String, invite: SocialInvite? = nil) {
        self.id = id
        self.name = name
        self.invite = invite
        owner = ColorBook.shared.owner
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        let back = Print.link("", icon: "Return") { [weak self] in self?.pop() }
        back.accessibilityLabel = "Back"
        back.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let label = Print.text(name, size: 19, weight: .bold)
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let profile = PrintAction(label, label: name, detail: "Open profile") { [weak self] in
            guard let self else { return }
            self.push(ProfilePage(self.id))
        }
        let options = Print.link("More") { [weak self] in self?.chatOptions() }
        options.setContentHuggingPriority(UILayoutPriority(765), for: .horizontal)
        options.accessibilityLabel = "Call, invite or block"
        let bar = Print.row([back, profile, options], gap: 10, equal: false)
        bar.alignment = .center
        installHeader(bar)
        if radio != nil { body.addArrangedSubview(music) }
        if let data = try? Data(contentsOf:draftFile),
           let content = try? JSONDecoder().decode([String:String].self,from:data) {
            draft.text = content["text"]
            key = UUID(uuidString:content["key"] ?? "") ?? UUID()
        }
        draft.addAction(UIAction { [weak self] _ in self?.key = UUID(); self?.storeDraft() },for:.editingChanged)
        let attachments = Print.column([], gap: 0)
        if let invite {
            if draft.text?.isEmpty != false {
                appendInvite(invite)
            } else if draft.text?.hasSuffix(invite.invitation) != true {
                let add = Print.link("Add invitation", action: {})
                add.accessibilityValue = invite.name
                add.addAction(UIAction { [weak self, weak add] _ in
                    self?.appendInvite(invite)
                    add?.removeFromSuperview()
                }, for: .touchUpInside)
                attachments.addArrangedSubview(add)
            }
        }
        body.addArrangedSubview(status)
        body.addArrangedSubview(history)
        sendControl.isEnabled = false
        sendControl.alpha = 0.5
        sendControl.backgroundColor = .lemonade
        sendControl.layer.cornerRadius = 15
        sendControl.setContentCompressionResistancePriority(UILayoutPriority(760), for: .horizontal)
        sendControl.widthAnchor.constraint(greaterThanOrEqualToConstant: 68).isActive = true
        draft.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        draft.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let inviteButton = Print.link("", icon: "FieldMap") { [weak self] in self?.chooseInvite() }
        inviteButton.accessibilityLabel = "Invite to a room or walk"
        inviteButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let input = Print.row([inviteButton, draft, sendControl], gap: 7, equal: false)
        input.alignment = .center
        let footer = Print.inset([attachments, input], on: .clear, pad: 0, gap: 0)
        footer.directionalLayoutMargins = .init(top: 6, leading: 0, bottom: 6, trailing: 0)
        installFooter(footer)
        draft.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.view.layoutIfNeeded()
            self.scrollToLatest()
        }, for: .editingDidBegin)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown),
                                               name: UIResponder.keyboardDidShowNotification, object: nil)
    }

    @objc private func keyboardShown() {
        guard draft.isFirstResponder else { return }
        view.layoutIfNeeded()
        scrollToLatest()
    }

    private func chatOptions() {
        view.endEditing(true)
        let menu = WalkPage()
        menu.loadViewIfNeeded()
        menu.body.addArrangedSubview(Print.display(name, size: 24))
        func add(_ title: String, _ action: @escaping () -> Void) {
            menu.body.addArrangedSubview(Print.link(title) { [weak menu] in
                menu?.dismiss(animated: true, completion: action)
            })
        }
        for kind in [CallKind.voice, .video] {
            add(kind.title) { [weak self] in
                guard let self else { return }
                self.startCall(kind, to: self.id)
            }
        }
        add("Invite to a room or walk") { [weak self] in self?.chooseInvite() }
        add("Block") { [weak self] in
            guard let self else { return }
            self.block(self.id)
        }
        menu.body.addArrangedSubview(Print.text("Tap a message you received to report it.", size: 15))
        add("Cancel") {}
        menu.sheetPresentationController?.detents = [.medium(), .large()]
        present(menu, animated: true)
    }

    private func chooseInvite() {
        guard presentedViewController == nil, owner == book.owner else { return }
        view.endEditing(true)
        let page = WalkPage()
        page.loadViewIfNeeded()
        page.body.addArrangedSubview(Print.display("Invite to…", size: 30))
        page.body.addArrangedSubview(Print.text("Choose a room or today’s color to add to your message."))
        let choices = [SocialInvite.color(ColorQuest.today().target)] + Station.allCases.map { SocialInvite.room($0) }
        for choice in choices {
            page.body.addArrangedSubview(PrintAction(choice.heading(), label: choice.name) { [weak self, weak page] in
                page?.dismiss(animated: true) { self?.appendInvite(choice) }
            })
        }
        page.body.addArrangedSubview(Print.link("Cancel") { [weak page] in page?.dismiss(animated: true) })
        page.sheetPresentationController?.detents = [.large()]
        present(page, animated: true)
    }
    private func appendInvite(_ choice: SocialInvite) {
        let current = draft.text ?? ""
        guard !current.hasSuffix(choice.invitation) else { return }
        draft.text = current.isEmpty ? choice.invitation : current + "  " + choice.invitation
        key = UUID()
        storeDraft()
    }
    private func storeDraft() {
        guard owner == book.owner else { return }
        do {
            try FileManager.default.createDirectory(at:draftFile.deletingLastPathComponent(),withIntermediateDirectories:true)
            let data = try JSONEncoder().encode(["text":draft.text ?? "", "key":key.uuidString])
            try data.write(to:draftFile,options:[.atomic,.completeFileProtection])
        } catch {
            status.isHidden = false
            status.text = "Couldn’t save your draft."
            UIAccessibility.post(notification: .announcement, argument: status.text)
        }
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let next = transitionCoordinator?.viewController(forKey: .to) ?? navigationController?.topViewController
        if !(next is InboxPage || next is PeoplePage) { radio?.stopRadio() }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startUpdates()
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        updates?.cancel()
        updates = nil
    }
    override func refresh() {
        music.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let stop = radio?.stopControl() { music.addArrangedSubview(stop) }
    }

    private func startUpdates() {
        guard viewIfLoaded?.window != nil, navigationController?.topViewController === self else { return }
        updates?.cancel()
        updates = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                if UIApplication.shared.applicationState == .active { await self?.read() }
                try? await Task.sleep(for:.seconds(6))
            }
        }
    }
    private func read() async {
        guard owner == book.owner else { return }
        do {
            let known = thread.map { $0.id.uuidString.lowercased() }
            let update: ThreadUpdate = try await cloud.rpc("thread", ["id": id.uuidString, "known": known])
            try Task.checkCancellation()
            guard viewIfLoaded?.window != nil, owner == book.owner,
                  UIApplication.shared.applicationState == .active else { return }
            let latest = update.merged(with: thread)
            let canSend = update.can_send
            sendControl.isEnabled = canSend
            sendControl.alpha = canSend ? 1 : 0.5
            status.isHidden = canSend && !latest.isEmpty
            status.text = canSend ? "Start with a color or invite a friend to a room." : "Follow each other to send messages."
            if thread != latest || sentMessage {
                let nearBottom = scroll.contentSize.height - scroll.bounds.height - scroll.contentOffset.y < 90
                let followLatest = thread.isEmpty || nearBottom || sentMessage
                sentMessage = false
                thread = latest
                history.arrangedSubviews.forEach { $0.removeFromSuperview() }
                for line in latest.reversed() { addMessage(line) }
                view.layoutIfNeeded()
                if followLatest { scrollToLatest() }
            }
            if let newest = thread.first(where: { $0.author == id && $0.seen != true }),
               navigationController?.topViewController === self, presentedViewController == nil,
               scroll.contentOffset.y + scroll.bounds.height >= scroll.contentSize.height - 44 {
                // A failed receipt can retry on the next poll without discarding a loaded conversation.
                try? await cloud.apply("read", ["id": id.uuidString, "key": newest.id.uuidString])
            }
        } catch {
            guard !Task.isCancelled else { return }
            sendControl.isEnabled = false
            sendControl.alpha = 0.5
            status.isHidden = false
            status.text = "Conversation unavailable. Retrying…"
            history.arrangedSubviews.forEach { $0.removeFromSuperview() }
            thread = []
        }
    }

    private func addMessage(_ line: WallLine) {
        let mine = line.author == cloud.user
        let message = Print.text(line.body, color: .ink)
        let note = Print.inset([message], on: mine ? .spearmint : .paper, pad: 12)
        note.layer.cornerRadius = 16
        let bubble = Print.column([], gap: 3)
        if mine { bubble.addArrangedSubview(note) }
        let invitation = SocialInvite.read(line.body)
        if let choice = invitation {
            bubble.addArrangedSubview(PrintAction(choice.heading(), label: "Open " + choice.name) { [weak self] in
                switch choice {
                case .room(let room, let track): self?.push(StationPage(room, track: track))
                case .color(let shade): self?.hunt(shade)
                }
            })
        }
        if mine {
            let receipt = Print.text(line.seen == true ? "Read" : "Sent", size: 13, weight: .medium)
            receipt.textAlignment = .right
            bubble.addArrangedSubview(receipt)
        } else {
            let action = PrintAction(note, label: line.body) { [weak self] in self?.report("message", id: line.id) }
            action.accessibilityHint = "Report this message"
            bubble.insertArrangedSubview(action, at: 0)
        }
        let lineView = Print.column([bubble], gap: 0)
        lineView.alignment = mine ? .trailing : .leading
        bubble.widthAnchor.constraint(lessThanOrEqualTo: lineView.widthAnchor, multiplier: 0.89).isActive = true
        if invitation != nil {
            bubble.widthAnchor.constraint(equalTo: lineView.widthAnchor, multiplier: 0.89).isActive = true
        }
        history.addArrangedSubview(lineView)
    }

    private func scrollToLatest() {
        let edge = max(0, scroll.contentSize.height - scroll.bounds.height)
        scroll.setContentOffset(CGPoint(x: 0, y: edge), animated: false)
    }

    private func send() {
        guard sendControl.isEnabled, owner == book.owner, let text = draft.text?.trimmingCharacters(in:.whitespacesAndNewlines), !text.isEmpty else { return }
        guard text.unicodeScalars.count <= 1000 else {
            notice("Message too long", "Use up to 1,000 characters. Your draft is still here.")
            return
        }
        let operation = key
        performWork { [weak self] in
            guard let self else { return }
            let person: Photographer = try await self.cloud.rpc("person",["id":self.id.uuidString])
            guard person.following && person.follows && !person.blocked else {
                throw ServiceError("Follow each other before sending. Your draft is saved.")
            }
            try await self.cloud.apply("send",["id":self.id.uuidString,"key":operation.uuidString,"text":text])
            self.sentMessage = true
            if self.key == operation {
                self.draft.text = ""
                self.key = UUID()
                self.storeDraft()
            }
            self.startUpdates()
        }
    }
}
