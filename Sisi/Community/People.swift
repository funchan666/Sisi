import UIKit

final class ProfilePage: MemberPage {
    override var stock: UIColor { .streetPaper }
    private let id: UUID
    private var load: Task<Void,Never>?
    init(_ id: UUID) { self.id = id; super.init(nibName:nil,bundle:nil) }
    required init?(coder:NSCoder) { return nil }

    override func refresh() {
        load?.cancel()
        load = Task { [weak self] in
            guard let self else { return }
            clear()
            header("Profile")
            body.addArrangedSubview(Print.link("Refresh") { [weak self] in self?.refresh() })
            do {
                let args = ["id":id.uuidString]
                let person: Photographer = try await cloud.rpc("person",args)
                let posts: [WallCard] = try await cloud.rpc("wall",["author":id.uuidString])
                try Task.checkCancellation()
                if let path = person.avatar {
                    let avatar = Print.art(nil,ratio:0.42,label:person.name,fit:true)
                    body.addArrangedSubview(avatar)
                    photo(path,in:avatar)
                }
                body.addArrangedSubview(Print.display(person.name, size: 36, design: .serif))
                if person.id == cloud.user {
                    let handle = Print.field("Display name",value:person.name)
                    body.addArrangedSubview(handle)
                    body.addArrangedSubview(Print.link("Save public name") { [weak self] in
                        self?.change("name",["text":handle.text ?? ""])
                    })
                    let use: (Data) -> Void = { [weak self] data in self?.avatar(data) }
                    body.addArrangedSubview(adaptive([
                        Print.link("Take portrait") { [weak self] in self?.camera(photo:use) },
                        Print.link("Choose portrait") { [weak self] in self?.library(photo:use) }
                    ]))
                    body.addArrangedSubview(Print.link("Inbox") { [weak self] in self?.push(InboxPage()) })
                } else {
                    body.addArrangedSubview(Print.button("Chat",orange:true) { [weak self] in self?.push(ChatPage(person.id,person.name)) })
                    body.addArrangedSubview(callButtons(for: person.id))
                    body.addArrangedSubview(Print.link(person.following ? "Unfollow" : "Follow") { [weak self] in
                        self?.change("follow",["id":person.id.uuidString,"on":!person.following])
                    })
                    body.addArrangedSubview(adaptive([
                        Print.link("Report") { [weak self] in self?.report("profile",id:person.id) },
                        Print.link("Block") { [weak self] in self?.block(person.id) }
                    ]))
                }
                if posts.isEmpty {
                    let empty = Print.text("No color cards to show yet.", weight: .bold)
                    body.addArrangedSubview(Print.sideBySide(empty, art: "FilmRoll", leading: true))
                }
                for post in posts {
                    let entry = card(post)
                    body.addArrangedSubview(entry)
                    body.setCustomSpacing(36, after: entry)
                }
            } catch {
                if !Task.isCancelled { body.addArrangedSubview(Print.text(error.localizedDescription)) }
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
    override func refresh() {
        clear()
        header("Blocked people")
        body.addArrangedSubview(Print.link("Refresh") { [weak self] in self?.refresh() })
        Task { [weak self] in
            guard let self else { return }
            do {
                let rows: [Photographer] = try await cloud.rpc("blocked")
                if rows.isEmpty { body.addArrangedSubview(Print.text("No one is blocked.")) }
                for p in rows {
                    body.addArrangedSubview(Print.link("Unblock " + p.name) { [weak self] in
                        self?.change("unblock",["id":p.id.uuidString])
                    })
                }
            } catch { notice("Couldn’t retrieve block list",error.localizedDescription) }
        }
    }
}

final class InboxPage: MemberPage {
    override var stock: UIColor { .streetPaper }
    override func refresh() {
        clear()
        header("Messages")
        body.addArrangedSubview(Print.link("Refresh") { [weak self] in self?.refresh() })
        performWork { [weak self] in
            guard let self else { return }
            let threads: [Conversation] = try await self.cloud.rpc("inbox")
            if threads.isEmpty {
                self.body.addArrangedSubview(Print.sideBySide(Print.display("Your first letter", size: 32, design: .serif),
                                                              art: "Mailbox", width: 106))
                self.body.addArrangedSubview(Print.text("When you follow each other, you can exchange messages from a photographer’s profile."))
            }
            for item in threads {
                let label = item.unread > 0 ? "\(item.name) · \(item.unread) unread" : item.name
                let name = Print.text(label, size: 20, weight: .heavy, color: .ink)
                let message = Print.text(item.body, size: 16, color: .ink)
                message.numberOfLines = 2
                message.lineBreakMode = .byTruncatingTail
                let letter = Print.inset([name, message], on: item.unread > 0 ? .lemonade : .paper)
                self.body.addArrangedSubview(PrintAction(letter, label: label, detail: item.body) { [weak self] in
                    self?.push(ChatPage(item.user_id, item.name))
                })
            }
        }
    }
}

final class ChatPage: MemberPage {
    override var stock: UIColor { .streetPaper }
    private let id: UUID
    private let name: String
    private let draft = Print.field("Message")
    private let history = Print.column([])
    private let status = Print.text("",size:15,weight:.bold)
    private var thread: [WallLine] = []
    private var key = UUID()
    private var updates: Task<Void,Never>?
    private let owner: String
    private var draftFile: URL {
        URL.applicationSupportDirectory.appending(path: "Walks-v1/\(owner)/\(id).draft")
    }
    init(_ id:UUID,_ name:String) {
        self.id = id
        self.name = name
        owner = ColorBook.shared.owner
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header(name)
        body.addArrangedSubview(callButtons(for: id))
        if let data = try? Data(contentsOf:draftFile),
           let content = try? JSONDecoder().decode([String:String].self,from:data) {
            draft.text = content["text"]
            key = UUID(uuidString:content["key"] ?? "") ?? UUID()
        }
        draft.addAction(UIAction { [weak self] _ in self?.key = UUID(); self?.storeDraft() },for:.editingChanged)
        body.addArrangedSubview(status)
        body.addArrangedSubview(draft)
        body.addArrangedSubview(Print.button("Send",orange:true) { [weak self] in self?.send() })
        body.addArrangedSubview(adaptive([
            Print.link("Profile") { [weak self] in guard let self else { return }; self.push(ProfilePage(self.id)) },
            Print.link("Block") { [weak self] in guard let self else { return }; self.block(self.id) }
        ]))
        body.addArrangedSubview(history)
    }
    private func storeDraft() {
        guard owner == book.owner else { return }
        do {
            try FileManager.default.createDirectory(at:draftFile.deletingLastPathComponent(),withIntermediateDirectories:true)
            let data = try JSONEncoder().encode(["text":draft.text ?? "", "key":key.uuidString])
            try data.write(to:draftFile,options:[.atomic,.completeFileProtection])
        } catch { status.text = "Couldn’t save your draft." }
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        updates?.cancel()
    }
    override func refresh() {
        updates?.cancel()
        updates = Task { [weak self] in
            while !Task.isCancelled {
                if UIApplication.shared.applicationState == .active { await self?.read() }
                try? await Task.sleep(for:.seconds(6))
            }
        }
    }
    private func read() async {
        guard owner == book.owner else { return }
        do {
            let known = thread.map { $0.id.uuidString.lowercased() }
            let update: ThreadUpdate = try await cloud.rpc("thread",["id":id.uuidString,"known":known])
            try Task.checkCancellation()
            guard viewIfLoaded?.window != nil, owner == book.owner,
                  UIApplication.shared.applicationState == .active else { return }
            status.text = update.can_send ? "You follow each other." : "You can send when you both follow each other."
            let latest = update.merged(with:thread)
            if thread != latest {
                thread = latest
                history.arrangedSubviews.forEach { $0.removeFromSuperview() }
                for line in thread {
                    let mine = line.author == cloud.user
                    let by = Print.text(mine ? (line.seen == true ? "You · Read" : "You · Sent") : name,
                                        size: 15, weight: .bold, color: .ink)
                    by.textAlignment = mine ? .right : .left
                    let note = Print.inset([by, Print.text(line.body, color: .ink)], on: mine ? .spearmint : .paper)
                    history.addArrangedSubview(note)
                    if !mine {
                        history.addArrangedSubview(Print.link("Report message") { [weak self] in self?.report("message",id:line.id) })
                    }
                }
            }
            if let newest = thread.first(where: { $0.author == id && $0.seen != true }) {
                try await cloud.apply("read",["id":id.uuidString,"key":newest.id.uuidString])
            }
        } catch {
            if !Task.isCancelled {
                history.arrangedSubviews.forEach { $0.removeFromSuperview() }
                thread = []
                status.text = "Conversation unavailable. Your draft is safe."
            }
        }
    }

    private func send() {
        guard owner == book.owner, let text = draft.text?.trimmingCharacters(in:.whitespacesAndNewlines), !text.isEmpty else { return }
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
            if self.key == operation {
                self.draft.text = ""
                self.key = UUID()
                self.storeDraft()
            }
            self.refresh()
        }
    }
}
