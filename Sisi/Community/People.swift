import UIKit

extension UUID {
    var friendCode: String {
        String(uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
    }
}

extension Print {
    static func profileBadge() -> UIView {
        let label = text("View profile", size: 13, weight: .bold, color: .ink)
        let badge = inset([label], on: .cornflower, pad: 0)
        badge.directionalLayoutMargins = .init(top: 4, leading: 9, bottom: 4, trailing: 9)
        badge.layer.cornerRadius = 8
        badge.layer.cornerCurve = .continuous
        let slot = column([badge], gap: 0)
        slot.alignment = .leading
        return slot
    }
}

extension WalkPage {
    func profileActions(name: String, follow: UIButton, message: UIButton, call: @escaping (CallKind) -> Void,
                        report: @escaping () -> Void, block: @escaping () -> Void) -> UIStackView {
        let flag = Print.control("Report", action: report)
        flag.accessibilityLabel = "Report " + name
        let stop = Print.control("Block", ink: .removalInk, action: block)
        stop.accessibilityLabel = "Block " + name
        let safety = adaptive([flag, stop], minimum: 112)
        return Print.column([adaptive([follow, message], minimum: 138), callButtons(call), safety], gap: 8)
    }

    fileprivate func copyFriendCodeButton() -> UIButton {
        Print.control("Copy my friend code", ink: .sheet, fill: .printInk) { [weak self] in
            guard let self, let code = self.cloud.user?.friendCode else { return }
            UIPasteboard.general.string = code
            self.notice("Code copied", "Share \(code) with a friend so they can find you in Sisi.")
        }
    }

    func identity(_ person: Photographer, note: String, size: CGFloat = 54,
                  textColor: UIColor = .ink, showsProfileLink: Bool = false) -> UIView {
        let image = Print.art(UIImage(named: "Walker"), ratio: 1, fit: true)
        image.widthAnchor.constraint(equalToConstant: size).isActive = true
        image.layer.cornerRadius = size / 2
        image.backgroundColor = .lemonade
        let pending = person.id == cloud.user ? person.pendingAvatar : nil
        if let path = pending ?? person.avatar {
            image.contentMode = .scaleAspectFill
            photo(path, in: image, pixels: 300)
        }
        let name = Print.text(person.name, size: size > 60 ? 23 : 18, weight: .heavy, color: textColor)
        let subtitle = Print.text(note, size: 14, weight: .medium, color: textColor.withAlphaComponent(0.8))
        let copy = Print.column([name, subtitle], gap: 4)
        if showsProfileLink { copy.addArrangedSubview(Print.profileBadge()) }
        let row = Print.row([image, copy], gap: 12, equal: false)
        row.alignment = .center
        return row
    }

}

extension MemberPage {
    func photographerLink(_ post: WallCard, invite: SocialInvite? = nil) -> UIView {
        let image = Print.art(nil, ratio: 1)
        image.widthAnchor.constraint(equalToConstant: 68).isActive = true
        image.layer.cornerRadius = 12
        image.backgroundColor = post.colors.first.map { Shade(rgb: $0).color } ?? .lemonade
        if let path = post.photos.first { photo(path, in: image, pixels: 256) }
        let place = [post.hue, post.city].filter { !$0.isEmpty }.joined(separator: " · ")
        let copy = Print.column([
            Print.text(post.name, size: 18, weight: .heavy, color: .ink),
            Print.text(place, size: 15, color: .indigoPrint),
            Print.profileBadge()
        ], gap: 4)
        let row = Print.row([image, copy], gap: 12, equal: false)
        row.alignment = .center
        let profile = PrintAction(row, label: post.name, detail: "View profile. " + place) {
            [weak self] in self?.push(ProfilePage(post.author, invite: invite))
        }
        return memberCard(profile, id: post.author, name: post.name, paper: .paper, post: post)
    }

    fileprivate func memberCard(_ profile: PrintAction, id: UUID, name: String, paper: UIColor,
                                post: WallCard? = nil) -> UIStackView {
        let line = adaptive([profile], minimum: 145, equal: false)
        if id != cloud.user { line.addArrangedSubview(memberOptions(id, name: name, post: post)) }
        let card = Print.inset([line], on: paper, pad: 11, gap: 9)
        card.layer.cornerRadius = 14
        card.layer.cornerCurve = .continuous
        return card
    }
}

final class PeoplePage: MemberPage {
    enum ListKind: String { case friends, following, followers, find }
    private let kind: ListKind
    private let invite: SocialInvite?
    weak var radio: StationPage?
    private var request: Task<Void, Never>?
    private let query = Print.field("Display name or friend code")
    private let results = Print.column([], gap: 10)
    private weak var stopButton: UIButton?
    private weak var followedGuides: GuidePanel?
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
        if let stop = radio?.stopControl() {
            stopButton = stop
            body.addArrangedSubview(stop)
        }
        if let invite { body.addArrangedSubview(invite.heading()) }
        if kind == .find {
            query.returnKeyType = .search
            query.autocorrectionType = .no
            query.autocapitalizationType = .none
            query.addAction(UIAction { [weak self] _ in self?.search() }, for: .editingDidEndOnExit)
            query.addAction(UIAction { [weak self] _ in
                guard let self, !self.searched.isEmpty else { return }
                self.searched = ""
                self.refresh()
            }, for: .editingChanged)
            body.addArrangedSubview(query)
            body.addArrangedSubview(Print.button("Search") { [weak self] in self?.search() })
            if let code = cloud.user?.friendCode {
                body.addArrangedSubview(Print.control("Copy my code · " + code) { [weak self] in
                    UIPasteboard.general.string = code
                    self?.notice("Code copied", "Share it with a friend so they can find you in Sisi.")
                })
            }
        }
        body.addArrangedSubview(results)
    }

    private func search() {
        let text = (query.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.caseInsensitiveCompare(cloud.user?.friendCode ?? "") == .orderedSame, !text.isEmpty {
            notice("That’s your own code", "Share it with a friend. To find them here, enter their code or full display name.")
            return
        }
        guard (2...40).contains(text.unicodeScalars.count) else {
            notice("Find a friend", "Enter their 12-character code or full display name of at least two characters.")
            return
        }
        query.resignFirstResponder()
        searched = text
        refresh()
    }

    override func refresh() {
        request?.cancel()
        results.arrangedSubviews.forEach { $0.removeFromSuperview() }
        followedGuides?.removeFromSuperview()
        followedGuides = nil
        if kind == .following, invite == nil {
            let section = followedGuideList()
            body.addArrangedSubview(section)
            followedGuides = section
        }
        if kind == .find {
            guard !searched.isEmpty else { discover(); return }
            let back = Print.control("Browse people") { [weak self] in
                self?.query.text = ""
                self?.searched = ""
                self?.refresh()
            }
            results.addArrangedSubview(back)
        }
        loadPeople(after: nil)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        request?.cancel()
    }

    private func openProfile(_ id: UUID) {
        radio?.stopRadio()
        stopButton?.removeFromSuperview()
        push(ProfilePage(id, invite: invite))
    }

    private func discover() {
        guard let owner = cloud.user else { return }
        let inbox = Print.column([], gap: 8)
        let wall = Print.column([], gap: 8)
        results.addArrangedSubview(inbox)
        results.addArrangedSubview(wall)
        let busy = Print.loading("Looking for people")
        results.addArrangedSubview(busy)
        if invite == nil {
            results.addArrangedSubview(guidePreview([.blue, .vinyl, .market, .rain]))
            results.addArrangedSubview(ProgramPhoto.retryRow(ink: ink))
        }
        request = Task { [weak self] in
            defer { busy.removeFromSuperview() }
            async let recentRequest: [WallCard] = Cloud.shared.rpc("wall")
            let followers: [Photographer]? = try? await Cloud.shared.social("people", ["mode": "followers"])
            guard !Task.isCancelled, let self, self.cloud.user == owner else { return }
            let visible = (followers ?? []).filter { $0.id != owner && $0.follows && !$0.blocked }
            let incoming = (visible.filter { !$0.following } + visible.filter { $0.following }).prefix(3)
            if !incoming.isEmpty {
                inbox.addArrangedSubview(Print.display("Following you", size: 22))
                for person in incoming {
                    inbox.addArrangedSubview(self.personRow(person, paper: .spearmint))
                }
            }
            if followers == nil || followers?.isEmpty == false {
                let label = followers == nil ? "Retry follower list" : "See all followers"
                inbox.addArrangedSubview(Print.control(label) { [weak self] in
                    guard let self else { return }
                    self.push(PeoplePage(.followers, invite: self.invite))
                })
            }
            do {
                let recent = try await recentRequest
                guard !Task.isCancelled, self.cloud.user == owner else { return }
                var shown = Set(incoming.map(\.id))
                shown.insert(owner)
                let authors = recent.filter { $0.status == "approved" && shown.insert($0.author).inserted }.prefix(5)
                if authors.isEmpty {
                    if self.invite != nil {
                        wall.addArrangedSubview(self.emptyState("Find someone you know",
                            "Share your code or search for a friend by their full display name.",
                            art: "Detective", layout: inbox.arrangedSubviews.isEmpty ? .page : .section))
                    } else if incoming.isEmpty {
                        wall.addArrangedSubview(Print.text("Share your code or enter a friend’s full display name to connect.", size: 15))
                    }
                    return
                }
                wall.addArrangedSubview(Print.display("From Moments", size: 23))
                wall.addArrangedSubview(Print.text("Open a profile to follow someone. Chat opens when you follow each other.", size: 15))
                for post in authors {
                    wall.addArrangedSubview(self.photographerLink(post, invite: self.invite))
                }
            } catch {
                guard !Task.isCancelled, self.cloud.user == owner else { return }
                wall.addArrangedSubview(Print.control("Retry Moments") { [weak self] in self?.refresh() })
            }
        }
    }

    private func loadPeople(after cursor: UUID?) {
        request?.cancel()
        let loading = Print.loading("Looking for people")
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
                if cursor == nil {
                    if people.isEmpty {
                        if let followedGuides {
                            followedGuides.whenEmpty = { [weak self] in self?.showEmptyList() }
                        } else { showEmptyList() }
                        return
                    }
                    if kind == .friends {
                        let hint = invite == nil ? "Open a profile to message or call." : "Choose a friend to review your invitation."
                        results.addArrangedSubview(Print.text(hint, size: 15))
                    }
                }
                for person in people {
                    results.addArrangedSubview(personRow(person))
                }
                if people.count == 20 { more("More people", after: people.last?.id) }
            } catch {
                guard !Task.isCancelled else { return }
                if cursor == nil {
                    let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in self?.refresh() }
                    results.addArrangedSubview(emptyState("Couldn’t load people", "Check your connection and try again.",
                                                         art: "Detective", layout: followedGuides == nil ? .page : .section,
                                                         action: retry))
                } else { more("Retry", after: cursor) }
            }
        }
    }

    private func personRow(_ person: Photographer, paper: UIColor = .stock(0xFFFDF7, 0xF1ECDF)) -> UIView {
        let relation = person.following && person.follows ? "Friends" :
            person.following ? "Following" : person.follows ? "Follows you" : ""
        let note = [relation, person.id.friendCode].filter { !$0.isEmpty }.joined(separator: " · ")
        let face = identity(person, note: note, showsProfileLink: true)
        let profile = PrintAction(face, label: person.name, detail: "View profile. " + note) { [weak self] in
            self?.openProfile(person.id)
        }
        let row = memberCard(profile, id: person.id, name: person.name, paper: paper)
        if kind == .friends, invite != nil {
            let action = "Review invitation"
            let message = Print.control(action, ink: .ink, fill: .lemonade) { [weak self] in
                guard let self else { return }
                let chat = ChatPage(person.id, person.name, invite: self.invite)
                chat.radio = self.radio
                self.push(chat)
            }
            message.accessibilityLabel = action + ", " + person.name
            row.addArrangedSubview(message)
        }
        return row
    }

    private func showEmptyList() {
        let heading: String
        let detail: String
        let picture: String
        switch kind {
        case .friends:
            heading = "No friends yet"
            detail = "Follow each other to chat, swap twist cards and watch together."
            picture = "FieldMap"
        case .following:
            heading = "Follow someone"
            detail = "Posts from people you follow appear under Moments."
            picture = "Bird"
        case .followers:
            heading = "No followers yet"
            detail = "Share your friend code so people you know can find your profile."
            picture = "Walker"
        case .find:
            let edit = Print.control("Edit search", ink: .ink, fill: .cornflower) { [weak self] in
                self?.query.becomeFirstResponder()
                self?.query.selectAll(nil)
            }
            results.addArrangedSubview(emptyState("No matches", "Check the full display name or try a 12-character friend code.",
                                                  art: "Detective", action: edit))
            return
        }
        let action: UIButton?
        if kind == .followers {
            action = copyFriendCodeButton()
        } else if navigationController?.viewControllers.dropLast().last is PeoplePage {
            action = nil
        } else {
            action = Print.control("Find friends", ink: .ink, fill: .lemonade) { [weak self] in
                guard let self else { return }
                self.radio?.stopRadio()
                self.stopButton?.removeFromSuperview()
                self.push(PeoplePage(.find, invite: self.invite))
            }
        }
        results.addArrangedSubview(emptyState(heading, detail, art: picture, action: action))
    }

    private func more(_ label: String, after cursor: UUID?) {
        let item = Print.control(label, action: {})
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
    private let editingProfile: Bool

    private let invite: SocialInvite?
    init(_ id: UUID, invite: SocialInvite? = nil, editing: Bool = false) {
        self.id = id
        self.editingProfile = editing
        self.invite = invite
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func refresh() {
        if editingProfile && importingMedia && id == cloud.user { return }
        load?.cancel()
        clear()
        let viewer = cloud.user
        let busy = Print.loading("Opening profile")
        if editingProfile {
            header("Edit profile")
            guard id == viewer else { return }
            body.addArrangedSubview(busy)
        } else {
            title = id == viewer ? "My profile" : "Profile"
            backRow(busy)
            setNeedsStatusBarAppearanceUpdate()
        }
        load = Task { [weak self] in
            guard let self else { return }
            defer { busy.removeFromSuperview() }
            do {
                let person = try await cloud.profile(id)
                try Task.checkCancellation()
                guard person.id == id, cloud.user == viewer else { return }
                let pending = person.id == viewer ? person.pendingAvatar : nil
                let note = pending == nil ? "Friend code · " + person.id.friendCode : "Photo under review"
                if editingProfile {
                    body.addArrangedSubview(identity(person, note: note, size: 96, textColor: .printInk))
                    editProfile(person)
                    return
                }
                clear()
                title = person.name
                profileHeader(person, photo: pending ?? person.avatar, note: note)
                if person.id == cloud.user {
                    ownProfileActions(person)
                } else {
                    relationship(person)
                }
                body.addArrangedSubview(Print.display("Moments", size: 24))
                loadPosts(before: nil)
            } catch {
                guard !Task.isCancelled, cloud.user == viewer else { return }
                if !editingProfile {
                    clear()
                    header("Profile")
                }
                let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in self?.refresh() }
                body.addArrangedSubview(emptyState("Profile unavailable", error.localizedDescription,
                                                  art: "Walker", layout: .section, action: retry))
            }
        }
    }

    private func profileHeader(_ person: Photographer, photo: String?, note: String) {
        let hasPhoto = photo?.isEmpty == false
        let ink: UIColor = hasPhoto ? .white : .printInk
        let name = Print.text(person.name, size: hasPhoto ? 32 : 26, weight: .heavy, color: ink)
        let subtitle = Print.text(note, size: 14, weight: .medium, color: ink)
        name.setContentCompressionResistancePriority(.required, for: .vertical)
        subtitle.setContentCompressionResistancePriority(.required, for: .vertical)
        let details = Print.column([name, subtitle], gap: 4)
        let caption: UIView
        if person.id == cloud.user {
            let edit = PrintAction(details, label: person.name, detail: note) { [weak self] in self?.openEditor() }
            edit.accessibilityHint = "Edit your profile photo and name"
            caption = edit
        } else {
            caption = details
        }
        guard let photo, hasPhoto else {
            backRow(caption)
            return
        }
        let portrait = ProfilePortrait(path: photo, caption: caption)
        addCover(portrait, showsBack: true)
        let square = portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor)
        square.priority = .defaultHigh
        let limit = portrait.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor, multiplier: 0.51)
        limit.priority = UILayoutPriority(990)
        NSLayoutConstraint.activate([
            square, limit,
            portrait.heightAnchor.constraint(greaterThanOrEqualTo: caption.heightAnchor, constant: 186),
            caption.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            caption.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            caption.bottomAnchor.constraint(equalTo: portrait.bottomAnchor, constant: -18)
        ])
    }

    private func openEditor() {
        guard id == cloud.user else { return }
        push(ProfilePage(id, editing: true))
    }

    private func ownProfileActions(_ person: Photographer) {
        body.addArrangedSubview(adaptive([
            Print.quickLink("Edit profile", art: "Camera", on: .lemonade, compact: true) { [weak self] in
                self?.openEditor()
            },
            Print.control("Copy my code") { [weak self] in
                UIPasteboard.general.string = person.id.friendCode
                self?.notice("Code copied", "Your friends can use this code in Find friends.")
            }
        ], minimum: 138))
        body.addArrangedSubview(adaptive([
            Print.quickLink("Find friends", art: "Walker", on: .cornflower, compact: true) { [weak self] in
                self?.push(PeoplePage(.find))
            },
            Print.quickLink("My friends", art: "Mailbox", on: .lemonade, compact: true) { [weak self] in
                self?.push(PeoplePage(.friends))
            }
        ], minimum: 138))
    }

    private func editProfile(_ person: Photographer) {
        let receive: (Data) -> Void = { [weak self] data in self?.previewAvatar(data) }
        let take = Print.quickLink("Take photo", art: "Camera", on: .lemonade) { [weak self] in
            guard let self, self.cloud.user == self.id else { return }
            self.view.endEditing(true)
            self.camera(photo: receive, preferFront: true)
        }
        let pick = Print.quickLink("Photo library", art: "Prints", on: .pool) { [weak self] in
            guard let self, self.cloud.user == self.id else { return }
            self.view.endEditing(true)
            self.library(photo: receive)
        }
        let sources = adaptive([take, pick], minimum: 143)
        let photo = Print.display("Profile photo", size: 22)
        body.addArrangedSubview(Print.column([photo, sources], gap: 9))
        if person.pendingAvatar != nil {
            body.addArrangedSubview(Print.text("Other members will see this photo after approval. Uploading again replaces the pending photo.", size: 15))
        }
        body.addArrangedSubview(Print.display("Display name", size: 22))
        let field = Print.field("Display name", value: nameDraft ?? person.name)
        field.addAction(UIAction { [weak self, weak field] _ in self?.nameDraft = field?.text }, for: .editingChanged)
        body.addArrangedSubview(field)
        body.addArrangedSubview(Print.text("Friends can search for your full name. For a one-character name, share your friend code.", size: 15))
        body.addArrangedSubview(Print.button("Save name") { [weak self] in
            guard let self, !self.importingMedia, self.cloud.user == self.id else { return }
            let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...40).contains(text.unicodeScalars.count) else {
                self.notice("Check your name", "Use 1 to 40 characters.")
                return
            }
            self.change("name", ["text": text]) { [weak self] in
                self?.pop()
            }
        })
    }

    private func relationship(_ person: Photographer) {
        let friends = person.following && person.follows
        let title = person.following ? "Following" : person.follows ? "Follow back" : "Follow"
        let follow = Print.quickLink(title, art: "Walker", on: person.following ? .lilac : .lemonade) { [weak self] in
            guard let self, !self.working else { return }
            if person.following {
                self.notice("Unfollow " + person.name + "?", "You’ll need to follow each other again to message or call.",
                            confirm: "Unfollow") { [weak self] in
                    self?.change("follow", ["id": person.id.uuidString, "on": false])
                }
            } else {
                self.change("follow", ["id": person.id.uuidString, "on": true])
            }
        }
        if person.following {
            follow.accessibilityTraits.insert(.selected)
            follow.accessibilityHint = "Tap to unfollow"
        }
        let message = Print.quickLink("Message", art: "Mailbox", on: .petal) { [weak self] in
            guard let self, !self.working else { return }
            if self.invite == nil,
               let chat = self.navigationController?.viewControllers.dropLast().last as? ChatPage,
               chat.id == person.id {
                self.pop()
                return
            }
            self.push(ChatPage(person.id, person.name, invite: self.invite))
        }
        let actions = profileActions(name: person.name, follow: follow, message: message, call: { [weak self] kind in
            self?.startCall(kind, to: person.id)
        }, report: { [weak self] in
            self?.report(.profile(person.id, name: person.name))
        }, block: { [weak self] in
            self?.block(person.id, name: person.name)
        })
        body.addArrangedSubview(actions)
        if let invite { body.addArrangedSubview(invite.heading()) }
        if friends, invite == nil {
            body.addArrangedSubview(Print.quickLink("Watch with " + person.name, art: "FilmRoll", on: .spearmint) { [weak self] in
                self?.chooseWatchRoom(with: person)
            })
        } else {
            let hint = friends ? "Review your invitation in the chat before sending." :
                person.following ? "You can message each other once they follow you back." :
                person.follows ? "Follow back to chat and share invitations." : "Follow each other to chat and share invitations."
            body.addArrangedSubview(Print.text(hint, size: 15, color: .printInk.withAlphaComponent(0.82)))
        }
        if person.following && !friends {
            body.addArrangedSubview(Print.control("Check follow status") { [weak self] in self?.refresh() })
        }
    }

    private func loadPosts(before cursor: UUID?) {
        let more = Print.control("Loading moments…", action: {})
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
                    if self.id == self.cloud.user {
                        let start = !self.book.failed && self.book.walks.isEmpty
                        let open = Print.control(start ? "Start a walk" : "Open My book", ink: .ink, fill: .spearmint) { [weak self] in
                            if start { self?.openToday() }
                            else { self?.push(BookPage()) }
                        }
                        body.addArrangedSubview(emptyState("Your first post",
                            start ? "Collect three photos in one color to make a card." : "Share a finished card from My book and track its review here.",
                            art: "PocketBook", layout: .section, action: open))
                    } else {
                        body.addArrangedSubview(emptyState("No public posts yet", "Cards this member shares will appear here.",
                                                          art: "FilmRoll", layout: .section))
                    }
                }
                for post in posts { body.addArrangedSubview(card(post)) }
                guard posts.count == 10 else { return }
                more.setTitle("More moments", for: .normal)
                body.addArrangedSubview(more)
                more.isEnabled = true
                more.addAction(UIAction { [weak self, weak more] _ in
                    more?.removeFromSuperview()
                    self?.loadPosts(before: posts.last?.id)
                }, for: .touchUpInside)
            } catch {
                guard !Task.isCancelled else { return }
                if cursor == nil {
                    more.removeFromSuperview()
                    let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in self?.refresh() }
                    body.addArrangedSubview(emptyState("Moments unavailable", "We couldn’t load this profile’s posts.",
                                                      art: "FilmRoll", layout: .section, action: retry))
                    return
                }
                more.setTitle("Retry moments", for: .normal)
                more.isEnabled = true
                more.addAction(UIAction { [weak self, weak more] _ in
                    more?.removeFromSuperview()
                    self?.loadPosts(before: cursor)
                }, for: .touchUpInside)
            }
        }
    }

    private func previewAvatar(_ data: Data) {
        guard editingProfile, cloud.user == id else { return }
        performWork("Preparing photo…") { [weak self] in
            let jpeg = try await ColorSample.avatarJPEG(data)
            guard let self, self.cloud.user == self.id, self.navigationController?.topViewController === self,
                  self.presentedViewController == nil, self.viewIfLoaded?.window != nil else { return }
            guard let image = UIImage(data: jpeg) else { throw WalkError.invalid }
            self.confirmAvatar(image, jpeg: jpeg)
        }
    }

    private func confirmAvatar(_ image: UIImage, jpeg: Data) {
        let page = WalkPage()
        page.loadViewIfNeeded()
        let title = Print.display("Use this photo?", size: 27)
        title.textAlignment = .center
        page.body.addArrangedSubview(title)
        let picture = AvatarPreview(image: image)
        picture.clipsToBounds = true
        picture.contentMode = .scaleAspectFill
        picture.isAccessibilityElement = true
        picture.accessibilityLabel = "New profile photo"
        picture.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        picture.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        let frame = Print.column([picture])
        frame.alignment = .center
        let width = picture.widthAnchor.constraint(equalToConstant: 196)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([width, picture.widthAnchor.constraint(lessThanOrEqualTo: frame.widthAnchor),
                                     picture.heightAnchor.constraint(equalTo: picture.widthAnchor)])
        page.body.addArrangedSubview(frame)
        let note = Print.text("We’ll upload the square crop for review. Other members will see your new photo after approval.", size: 16)
        note.textAlignment = .center
        page.body.addArrangedSubview(note)
        let path = id.uuidString.lowercased() + "/portrait/" + UUID().uuidString.lowercased() + ".jpg"
        page.body.addArrangedSubview(Print.button("Use photo", orange: true) { [weak self, weak page] in
            guard let self, let page, self.cloud.user == self.id, self.presentedViewController === page else { return }
            page.performWork("Uploading photo…") { [weak self, weak page] in
                guard let self, let page, self.presentedViewController === page, !page.isBeingDismissed else { return }
                page.isModalInPresentation = true
                page.view.isUserInteractionEnabled = false
                defer {
                    page.isModalInPresentation = false
                    page.view.isUserInteractionEnabled = true
                }
                try await self.cloud.submitAvatar(jpeg, path: path, owner: self.id)
                guard self.cloud.user == self.id, self.presentedViewController === page else { return }
                page.dismiss(animated: true) { [weak self] in
                    guard let self, self.cloud.user == self.id else { return }
                    self.refresh()
                    UIAccessibility.post(notification: .announcement, argument: "Photo submitted for review")
                }
            }
        })
        page.body.addArrangedSubview(Print.control("Cancel") { [weak page] in
            guard let page, !page.working else { return }
            page.dismiss(animated: true)
        })
        page.sheetPresentationController?.detents = [.large()]
        present(page, animated: true)
    }
}

private final class ProfilePortrait: UIView {
    private let path: String
    private let viewer = Cloud.shared.user
    private let picture = UIImageView()
    private let shade = CAGradientLayer()
    private let caption: UIView
    private let loading = SisiDots(ink: .paper)
    private var request: Task<Void, Never>?
    private lazy var retry = Print.control("Retry photo", ink: .ink, fill: .lemonade) { [weak self] in
        self?.fetch()
    }

    init(path: String, caption: UIView) {
        self.path = path
        self.caption = caption
        super.init(frame: .zero)
        backgroundColor = .ink
        clipsToBounds = true
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        addSubview(picture)
        shade.colors = [0, 0.64, 0.88].map { UIColor.ink.withAlphaComponent($0).cgColor }
        layer.addSublayer(shade)
        caption.translatesAutoresizingMaskIntoConstraints = false
        addSubview(caption)
        retry.isHidden = true
        let indicators: [UIView] = [loading, retry]
        for indicator in indicators {
            indicator.translatesAutoresizingMaskIntoConstraints = false
            addSubview(indicator)
            let center = indicator.centerYAnchor.constraint(equalTo: centerYAnchor)
            center.priority = .defaultHigh
            NSLayoutConstraint.activate([
                center,
                indicator.centerXAnchor.constraint(equalTo: caption.centerXAnchor),
                indicator.bottomAnchor.constraint(lessThanOrEqualTo: caption.topAnchor, constant: -10),
                indicator.widthAnchor.constraint(lessThanOrEqualTo: caption.widthAnchor)
            ])
        }
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.width, bounds.height * 1.44)
        picture.frame = CGRect(x: (bounds.width - side) / 2, y: min(0, (bounds.height - side) * 0.2),
                               width: side, height: side)
        let height = max(80, bounds.height - caption.frame.minY + 80)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.frame = CGRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
        shade.locations = [0, NSNumber(value: Double(80 / height)), 1]
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            request?.cancel()
            picture.image = nil
        } else {
            fetch()
        }
    }

    private func fetch() {
        request?.cancel()
        retry.isHidden = true
        loading.isHidden = false
        request = Task { [weak self, path, viewer] in
            guard !Task.isCancelled, Cloud.shared.user == viewer else { return }
            let image = try? await Cloud.shared.memberPhoto(path, pixels: 1536)
            guard let self, !Task.isCancelled, self.window != nil, self.viewer == Cloud.shared.user else { return }
            self.picture.image = image
            self.loading.isHidden = true
            self.retry.isHidden = image != nil
        }
    }
}

private final class AvatarPreview: UIImageView {
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = min(bounds.width, bounds.height) / 2
    }
}

final class BlockedPage: MemberPage {
    private var request: Task<Void, Never>?
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        request?.cancel()
    }

    override func refresh() {
        request?.cancel()
        clear()
        header("Blocked people")
        guard let owner = cloud.user else { return }
        body.addArrangedSubview(Print.control("Refresh") { [weak self] in self?.refresh() })
        let guideList = blockedGuides()
        body.addArrangedSubview(guideList)
        let loading = Print.loading("Checking your list")
        body.addArrangedSubview(loading)
        request = Task { [weak self] in
            defer { loading.removeFromSuperview() }
            do {
                let rows: [Photographer] = try await Cloud.shared.rpc("blocked")
                guard let self, !Task.isCancelled, self.cloud.user == owner else { return }
                if rows.isEmpty {
                    guideList.whenEmpty = { [weak self] in
                        guard let self else { return }
                        self.body.addArrangedSubview(self.emptyState("No one blocked",
                            "People you block will appear here. You can unblock them at any time.", art: "Walker"))
                    }
                } else {
                    body.addArrangedSubview(Print.display("Blocked members", size: 22))
                }
                for person in rows where person.id != owner {
                    let identity = Print.column([Print.text(person.name, size: 18, weight: .bold),
                                                 Print.text(person.id.friendCode, size: 14, mono: true)], gap: 4)
                    let unblock = Print.control("Unblock", ink: .ink, fill: .spearmint) { [weak self] in
                        self?.confirmUnblock(person, owner: owner)
                    }
                    unblock.accessibilityLabel = "Unblock " + person.name
                    let report = Print.control("Report profile") { [weak self] in
                        self?.report(.profile(person.id, name: person.name))
                    }
                    report.accessibilityLabel = "Report profile, " + person.name
                    body.addArrangedSubview(Print.column([identity, adaptive([report, unblock], minimum: 136)], gap: 8))
                }
            } catch {
                guard let self, !Task.isCancelled, self.cloud.user == owner else { return }
                body.addArrangedSubview(emptyState("Couldn’t load your list",
                    "Tap Refresh to check your blocked people again.", art: "Detective"))
            }
        }
    }

    private func confirmUnblock(_ person: Photographer, owner: UUID) {
        guard cloud.user == owner, person.id != owner else { return }
        notice("Unblock " + person.name + "?",
               "You’ll need to follow each other again to chat. Unblocking doesn’t undo reports or remove a block set by the other person.",
               confirm: "Unblock") { [weak self] in
            self?.moderate("unblock", ["id": person.id.uuidString], owner: owner) { [weak self] in
                self?.refresh()
                self?.notice("Unblocked", person.name + " was removed from your blocked list.")
            }
        }
    }
}

final class InboxPage: MemberPage {
    private let invite: SocialInvite?
    private var request: Task<Void, Never>?
    private let recent = Print.column([], gap: 10)
    private let status = Print.text("Checking messages…", size: 15)
    private var conversations: [Conversation]?
    private var unreadOnly = false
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
        if homeSection == nil { header(invite == nil ? "Chats" : "Invite a friend") }
        if let stop = radio?.stopControl() { body.addArrangedSubview(stop) }
        if let invite {
            body.addArrangedSubview(invite.heading())
            body.addArrangedSubview(Print.text("Choose a friend, then review your invitation before sending.", size: 15))
            body.addArrangedSubview(Print.control("Copy invitation") { [weak self] in
                UIPasteboard.general.string = invite.invitation
                self?.notice("Invitation copied", invite.invitation)
            })
        }
        let friends = Print.quickLink(invite == nil ? "Friends" : "Choose friend", art: "Mailbox", on: .lemonade) { [weak self] in
            guard let self else { return }
            let people = PeoplePage(.friends, invite: self.invite)
            people.radio = self.radio
            self.push(people)
        }
        if invite == nil {
            body.addArrangedSubview(adaptive([
                friends, Print.quickLink("Find friends", art: "Walker", on: .cornflower) { [weak self] in
                    self?.push(PeoplePage(.find))
                }
            ], minimum: 139))
            body.addArrangedSubview(Print.quickLink("Invite a friend to watch", art: "FilmRoll", on: .spearmint, compact: true) { [weak self] in
                self?.chooseWatchRoom()
            })
        } else { body.addArrangedSubview(friends) }
        let title = Print.display("Recent", size: 23)
        let refresh = Print.control("Refresh") { [weak self] in self?.checkInbox() }
        let line = adaptive([title, Print.trailing(refresh)])
        body.addArrangedSubview(line)
        body.setCustomSpacing(9, after: line)
        body.addArrangedSubview(status)
        body.setCustomSpacing(5, after: status)
        body.addArrangedSubview(recent)
        conversations = nil
        renderThreads()
        checkInbox()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        request?.cancel()
        request = nil
    }

    private var inboxFailures = 0

    private func checkInbox() {
        request?.cancel()
        guard let owner = cloud.user else { return }
        status.isHidden = false
        status.text = "Checking messages…"
        request = Task { [weak self] in
            while !Task.isCancelled, self != nil, Cloud.shared.user == owner {
                if UIApplication.shared.applicationState == .active && self?.view.window?.windowScene?.activationState == .foregroundActive {
                    await self?.readInbox(owner)
                }
                do { try await Task.sleep(for: .seconds(NetworkPolicy.delay(base:12, failures:self?.inboxFailures ?? 0))) } catch { return }
            }
        }
    }

    private func readInbox(_ owner: UUID) async {
        do {
            let threads: [Conversation] = try await cloud.rpc("inbox")
            guard !Task.isCancelled, cloud.user == owner else { return }
            status.isHidden = true
            inboxFailures = 0
            guard conversations != threads else { return }
            conversations = threads
            renderThreads()
        } catch {
            guard !Task.isCancelled, cloud.user == owner else { return }
            inboxFailures += 1
            cloud.report("messages")
            conversations = nil
            recent.arrangedSubviews.forEach { $0.removeFromSuperview() }
            status.isHidden = true
            recent.addArrangedSubview(emptyState("Couldn’t load chats",
                "We’ll keep trying. Tap Refresh to check again now.", art: "Mailbox",
                layout: invite == nil ? .page : .section))
        }
    }

    private func renderThreads() {
        recent.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let conversations else { return }
        guard !conversations.isEmpty else {
            unreadOnly = false
            if invite == nil {
                recent.addArrangedSubview(emptyState("Who’s on your mind?",
                    "Share your code with a friend. Once you follow each other, you can chat here.",
                    art: "InboxDelivery", action: copyFriendCodeButton()))
            } else {
                recent.addArrangedSubview(emptyState("No recent chats", "Choose a friend above or copy the invitation to share it.",
                                                      art: "InboxDelivery", layout: .section))
            }
            return
        }
        let unread = conversations.filter { $0.unread > 0 }
        if invite == nil {
            let tabs = [false, true].map { only in
                let title = only ? "Unread · \(unread.count)" : "All chats"
                return Print.option(title, selected: only == unreadOnly) { [weak self] in
                    guard let self, self.unreadOnly != only else { return }
                    self.unreadOnly = only
                    self.renderThreads()
                }
            }
            recent.addArrangedSubview(adaptive(tabs, minimum: 120))
        }
        let filtered = unreadOnly ? unread : conversations
        if filtered.isEmpty {
            recent.addArrangedSubview(emptyState("All caught up", "New messages will land here. Your conversations are in All chats.", art: "Mailbox"))
        }
        for (position, item) in filtered.enumerated() {
            if position > 0 {
                let rule = UIView()
                rule.backgroundColor = .printInk.withAlphaComponent(0.13)
                rule.heightAnchor.constraint(equalToConstant: 1).isActive = true
                recent.addArrangedSubview(rule)
            }
            let unread = item.unread > 0
            let parts = SocialInvite.split(item.body)
            let preview = [parts.note, parts.attachment?.name].compactMap { $0 }
                .filter { !$0.isEmpty }.joined(separator: " · ")
            let name = Print.text(item.name, size: 18, weight: unread ? .heavy : .bold)
            let message = Print.text(preview, size: 16, weight: unread ? .semibold : .regular,
                                     color: .printInk.withAlphaComponent(unread ? 1 : 0.77))
            message.numberOfLines = 2
            message.lineBreakMode = .byTruncatingTail
            let stamp = LetterTime.label(item.created)
            let meta = [unread ? "\(item.unread) unread" : nil, stamp].compactMap { $0 }.joined(separator: "  ·  ")
            let copy = Print.column([name, message], gap: 4)
            if !meta.isEmpty {
                copy.addArrangedSubview(Print.text(meta, size: 13, weight: unread ? .bold : .medium,
                                                   color: unread ? .stock(0x44328A, 0xFFDB54) : .printInk.withAlphaComponent(0.72)))
            }
            let colors: [UIColor] = [.pool, .petal, .lilac, .spearmint, .cornflower]
            let index = Int(item.user_id.uuid.0) % colors.count
            let initial = Print.text(String(item.name.prefix(1)).uppercased(), size: 22, weight: .heavy, color: .ink)
            initial.numberOfLines = 1
            initial.adjustsFontSizeToFitWidth = true
            initial.minimumScaleFactor = 0.4
            initial.textAlignment = .center
            initial.backgroundColor = unread ? .lemonade : colors[index]
            initial.widthAnchor.constraint(equalToConstant: 44).isActive = true
            initial.heightAnchor.constraint(equalTo: initial.widthAnchor).isActive = true
            let profile = PrintAction(initial, label: "View profile, " + item.name) { [weak self] in
                guard let self else { return }
                self.radio?.stopRadio()
                self.push(ProfilePage(item.user_id, invite: self.invite))
            }
            initial.layer.cornerRadius = 22
            let letter = Print.inset([copy], on: .clear, pad: 0)
            letter.directionalLayoutMargins = .init(top: 7, leading: 0, bottom: 7, trailing: 0)
            let row = PrintAction(letter, label: item.name, detail: [meta, preview].joined(separator: " ")) { [weak self] in
                guard let self else { return }
                let chat = ChatPage(item.user_id, item.name, invite: self.invite)
                chat.radio = self.radio
                self.push(chat)
            }
            letter.layer.cornerRadius = 0
            row.accessibilityHint = "Open conversation"
            let thread = Print.row([profile, row], gap: 10, equal: false)
            thread.alignment = .center
            let line = adaptive([thread], minimum: 133, equal: false)
            if item.user_id != cloud.user {
                line.addArrangedSubview(memberOptions(item.user_id, name: item.name, ink: .printInk))
            }
            recent.addArrangedSubview(line)
        }
    }
}

final class ChatPage: MemberPage, UIScrollViewDelegate {
    override var stock: UIColor { .streetPaper }
    fileprivate let id: UUID
    private let name: String
    private let music = Print.column([], gap: 0)
    private let contact = RoomPortrait(side: 40, ring: .paper)
    private var contactTask: Task<Void, Never>?
    private let draft = Print.field("Message")
    private let attachments = Print.column([], gap: 3)
    private let lengthHint = Print.text("", size: 14, weight: .semibold)
    private var attached: SocialInvite?
    private var offer: SocialInvite?
    private var composed: String {
        let note = draft.text ?? ""
        return attached?.appending(to: note) ?? note
    }
    private var outgoing: String { composed.trimmingCharacters(in: .whitespacesAndNewlines) }
    private let history = Print.column([])
    private weak var firstMessageHint: UIView?
    private let newMessages = Print.column([], gap: 0)
    private var readTask: Task<Void, Never>?
    private var marked = Set<UUID>()
    private var boundaries: [WallLine] = []
    private var browsingHistory: Bool { !boundaries.isEmpty }
    private var openingPage = false
    private var failures = 0
    private var divider: UUID?
    private lazy var older = Print.control("Earlier messages") { [weak self] in self?.turnPage(older: true) }
    private lazy var newer = Print.control("Newer messages") { [weak self] in self?.turnPage(older: false) }
    private lazy var jump = Print.control("Back to latest", ink: .ink, fill: .lemonade) { [weak self] in
        self?.returnToLatest()
    }
    private weak var composer: UIStackView?
    private var compact = false
    private var atLatest: Bool {
        scroll.bounds.height > 0 && scroll.contentOffset.y + scroll.bounds.height >= scroll.contentSize.height - 12
    }
    private let status = Print.text("Opening conversation…", size: 15, weight: .bold)
    private var canMessage = false
    private var sending = false
    private var refreshedOnce = false
    private var draftSaved = true
    private var messageViews: [UUID: UIView] = [:]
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
        let caption = Print.text("View profile", size: 13, weight: .bold, color: .stock(0x44328A, 0xAACBFF))
        caption.numberOfLines = 1
        caption.lineBreakMode = .byTruncatingTail
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        contact.show(name, path: nil)
        let identity = Print.row([contact, Print.column([label, caption], gap: 2)], gap: 9, equal: false)
        identity.alignment = .center
        let profile = PrintAction(identity, label: name, detail: "View profile") { [weak self] in
            guard let self else { return }
            if let previous = self.navigationController?.viewControllers.dropLast().last as? ProfilePage, previous.id == self.id {
                self.pop()
                return
            }
            self.push(ProfilePage(self.id))
        }
        let options = Print.control("More") { [weak self] in self?.chatOptions() }
        options.setContentHuggingPriority(UILayoutPriority(765), for: .horizontal)
        options.accessibilityLabel = "Invite, report or block"
        let bar = Print.row([back, profile, options], gap: 10, equal: false)
        bar.alignment = .center
        let header = Print.inset([bar], on: .clear, pad: 0)
        header.directionalLayoutMargins = .init(top: 0, leading: 0, bottom: 9, trailing: 0)
        installHeader(header)
        if radio != nil { body.addArrangedSubview(music) }
        restoreDraft()
        draft.addAction(UIAction { [weak self] _ in self?.draftChanged() }, for: .editingChanged)
        if let invite, attached?.invitation != invite.invitation {
            if outgoing.isEmpty { attach(invite) }
            else { offer = invite }
        }
        renderAttachment()
        lengthHint.textAlignment = .right
        lengthHint.numberOfLines = 1
        lengthHint.adjustsFontSizeToFitWidth = true
        body.addArrangedSubview(status)
        older.isHidden = true
        newer.isHidden = true
        jump.isHidden = true
        body.addArrangedSubview(older)
        body.addArrangedSubview(history)
        body.addArrangedSubview(adaptive([newer, jump], minimum: 140))
        updateSend()
        sendControl.backgroundColor = .lemonade
        sendControl.layer.cornerCurve = .continuous
        sendControl.layer.cornerRadius = 16
        sendControl.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        sendControl.titleLabel?.numberOfLines = 1
        sendControl.titleLabel?.adjustsFontSizeToFitWidth = true
        sendControl.titleLabel?.minimumScaleFactor = 0.55
        sendControl.setContentCompressionResistancePriority(UILayoutPriority(760), for: .horizontal)
        sendControl.widthAnchor.constraint(greaterThanOrEqualToConstant: 68).isActive = true
        draft.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        draft.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let inviteButton = Print.link("", icon: "MatchPair") { [weak self] in self?.chooseInvite() }
        inviteButton.accessibilityLabel = "Cards & invites"
        inviteButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let input = Print.row([inviteButton, draft, sendControl], gap: 7, equal: false)
        input.alignment = .center
        let buttonLimit = sendControl.widthAnchor.constraint(lessThanOrEqualTo: input.widthAnchor, multiplier: 0.38)
        buttonLimit.priority = UILayoutPriority(990)
        buttonLimit.isActive = true
        scroll.delegate = self
        newMessages.isHidden = true
        let footer = Print.inset([newMessages, attachments, lengthHint, input], on: .clear, pad: 0, gap: 0)
        footer.directionalLayoutMargins = .init(top: 6, leading: 0, bottom: 6, trailing: 0)
        composer = footer
        installFooter(footer)
        draft.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.view.layoutIfNeeded()
            if !self.browsingHistory { self.scrollToLatest() }
        }, for: .editingDidBegin)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown),
                                               name: UIResponder.keyboardDidShowNotification, object: nil)
    }

    @objc private func keyboardShown() {
        guard draft.isFirstResponder else { return }
        view.layoutIfNeeded()
        if !browsingHistory { scrollToLatest() }
        markReadIfVisible()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let span = view.keyboardLayoutGuide.layoutFrame.minY - view.safeAreaLayoutGuide.layoutFrame.minY
        let small = span > 0 && span < 295
        guard let composer, small != compact else { return }
        compact = small
        let extras = [newMessages, attachments, lengthHint] as [UIView]
        for (index, item) in extras.enumerated() {
            item.removeFromSuperview()
            if small { body.addArrangedSubview(item) }
            else { composer.insertArrangedSubview(item, at:index) }
        }
        composer.directionalLayoutMargins = .init(top:small ? 0 : 6, leading:0, bottom:small ? 0 : 6, trailing:0)
    }

    private func chatOptions() {
        view.endEditing(true)
        let menu = WalkPage()
        menu.loadViewIfNeeded()
        menu.body.addArrangedSubview(Print.display(name, size: 24))
        menu.body.addArrangedSubview(Print.quickLink("Cards & invites", art: "MatchPair", on: .lemonade) {
            [weak self, weak menu] in
            menu?.dismiss(animated: true) { [weak self] in self?.chooseInvite() }
        })
        menu.body.addArrangedSubview(Print.control("Report profile") { [weak self, weak menu] in
            menu?.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                self.report(.profile(self.id, name: self.name))
            }
        })
        menu.body.addArrangedSubview(Print.control("Block", ink: .removalInk) { [weak self, weak menu] in
            menu?.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                self.block(self.id, name: self.name)
            }
        })
        menu.body.addArrangedSubview(Print.text("To report a specific message or invitation, tap Report below it.", size: 15))
        menu.body.addArrangedSubview(Print.control("Cancel") { [weak menu] in menu?.dismiss(animated: true) })
        menu.sheetPresentationController?.detents = [.medium(), .large()]
        present(menu, animated: true)
    }

    private func answer(_ scene: PartyScene) {
        guard owner == book.owner, !sending, presentedViewController == nil else { return }
        guard canMessage else {
            notice("Can’t reply yet", status.text ?? "Follow each other to reply to this card.")
            return
        }
        view.endEditing(true)
        let sheet = WalkPage()
        sheet.loadViewIfNeeded()
        sheet.body.addArrangedSubview(Print.partyTitle("Your twist", sticker: "MatchPair"))
        sheet.body.addArrangedSubview(Print.text(scene.question, size: 21, weight: .bold))
        sheet.body.addArrangedSubview(Print.text("Pick an ending to add it to your draft. Edit it before sending.", size: 15))
        let palette: [UIColor] = [.lemonade, .petal, .pool]
        for (index, option) in scene.options.enumerated() {
            let tile = Print.inset([Print.display(option.label, size: 21, color: .ink),
                                    Print.text(option.ending, size: 16, color: .ink)], on: palette[index])
            sheet.body.addArrangedSubview(PrintAction(tile, label: option.label, detail: option.ending) { [weak self, weak sheet] in
                sheet?.dismiss(animated: true) {
                    guard let self, self.owner == self.book.owner, self.canMessage, !self.sending else { return }
                    let old = self.draft.text ?? ""
                    let text = old + (old.isEmpty ? "" : " ") + option.ending
                    guard (self.attached?.appending(to: text) ?? text).unicodeScalars.count <= 1000 else {
                        self.notice("Not enough space", "Shorten your draft before adding an ending.")
                        return
                    }
                    self.draft.text = text
                    self.draftChanged()
                    self.draft.becomeFirstResponder()
                }
            })
        }
        sheet.body.addArrangedSubview(Print.control("Write my own") { [weak self, weak sheet] in
            sheet?.dismiss(animated: true) {
                guard let self, self.owner == self.book.owner, self.canMessage, !self.sending else { return }
                self.draft.becomeFirstResponder()
            }
        })
        sheet.body.addArrangedSubview(Print.control("Cancel") { [weak sheet] in sheet?.dismiss(animated: true) })
        present(sheet, animated: true)
    }

    private func chooseInvite() {
        guard presentedViewController == nil, owner == book.owner else { return }
        view.endEditing(true)
        let page = WalkPage()
        page.loadViewIfNeeded()
        page.body.addArrangedSubview(Print.display("Play together", size: 30))
        page.body.addArrangedSubview(Print.quickLink("Choose a twist card", art: "MatchPair", on: .lilac) { [weak self, weak page] in
            page?.dismiss(animated: true) { self?.pickTwist { [weak self] choice in self?.attach(choice) } }
        })
        page.body.addArrangedSubview(Print.text("Choose a room or today’s color to add to your message."))
        let choices = LiveWalk.allCases.map { SocialInvite.live($0) } + [SocialInvite.color(ColorQuest.today().target)]
            + Station.allCases.map { SocialInvite.room($0) }
        for choice in choices {
            page.body.addArrangedSubview(PrintAction(choice.heading(), label: choice.name) { [weak self, weak page] in
                page?.dismiss(animated: true) { self?.attach(choice) }
            })
        }
        page.body.addArrangedSubview(Print.control("Cancel") { [weak page] in page?.dismiss(animated: true) })
        page.sheetPresentationController?.detents = [.large()]
        present(page, animated: true)
    }
    private func renderAttachment() {
        defer { attachments.isHidden = attachments.arrangedSubviews.isEmpty }
        attachments.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let offer {
            let action = attached == nil ? "Add" : "Replace with"
            let button = Print.control("\(action) \(offer.name)", ink: .ink, fill: .cornflower) { [weak self] in self?.attach(offer) }
            button.titleLabel?.numberOfLines = 1
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            attachments.addArrangedSubview(button)
        }
        guard let attached else { return }
        let name = Print.text(attached.name, size: 15, weight: .bold, color: .ink)
        name.numberOfLines = 1
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let remove = Print.control("Remove", ink: .indigoPrint, fill: .paper) { [weak self] in
            guard let self else { return }
            self.attached = nil
            self.renderAttachment()
            self.draftChanged()
        }
        remove.accessibilityLabel = "Remove invitation"
        remove.titleLabel?.numberOfLines = 1
        remove.titleLabel?.adjustsFontSizeToFitWidth = true
        remove.setContentHuggingPriority(UILayoutPriority(760), for: .horizontal)
        let row = Print.row([name, remove], equal: false)
        row.alignment = .center
        remove.widthAnchor.constraint(lessThanOrEqualTo: row.widthAnchor, multiplier: 0.42).isActive = true
        let band = Print.inset([row], on: .spearmint, pad: 0)
        band.directionalLayoutMargins = .init(top: 4, leading: 12, bottom: 4, trailing: 4)
        band.layer.cornerRadius = 16
        attachments.addArrangedSubview(band)
    }

    private func attach(_ choice: SocialInvite) {
        guard owner == book.owner else { return }
        let candidate = choice.appending(to: draft.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard candidate.unicodeScalars.count <= 1000 else {
            notice("Invitation won’t fit", "Shorten your message or send it first. Your draft hasn’t changed.")
            return
        }
        if let attached, attached.invitation != choice.invitation {
            notice("Replace the invitation?", "\(choice.name) will replace \(attached.name). Your note stays in the draft.",
                   confirm: "Replace invitation") { [weak self] in self?.setAttachment(choice) }
        } else {
            setAttachment(choice)
        }
    }

    private func setAttachment(_ choice: SocialInvite) {
        guard owner == book.owner else { return }
        attached = choice
        offer = nil
        renderAttachment()
        draftChanged()
    }

    private func draftChanged() {
        key = UUID()
        storeDraft()
        updateSend()
    }

    private func updateSend() {
        let count = outgoing.unicodeScalars.count
        lengthHint.isHidden = count < 900
        lengthHint.text = count > 1000 ? "Remove \(count - 1000) characters to send" : "\(count) / 1,000"
        lengthHint.textColor = count > 1000 ? .stock(0xA03028, 0xFFB5AD) : .printInk
        sendControl.isEnabled = canMessage && !sending && (1...1000).contains(count)
        sendControl.alpha = sendControl.isEnabled ? 1 : 0.5
        sendControl.setTitle(sending ? "Sending…" : "Send", for: .normal)
    }

    @discardableResult
    private func restoreDraft() -> Bool {
        guard draftSaved, owner == book.owner, let data = try? Data(contentsOf: draftFile),
              let saved = try? JSONDecoder().decode(LetterDraft.self, from: data), saved.key != key else { return false }
        let parts = SocialInvite.split(saved.text)
        draft.text = parts.note
        attached = parts.attachment
        key = saved.key
        if offer?.invitation == attached?.invitation { offer = nil }
        return true
    }

    private func storeDraft() {
        guard owner == book.owner else { return }
        do {
            try PrivateFiles.prepare(draftFile.deletingLastPathComponent())
            let data = try JSONEncoder().encode(LetterDraft(text: composed, key: key))
            try data.write(to:draftFile,options:[.atomic,.completeFileProtection])
            draftSaved = true
        } catch {
            draftSaved = false
            firstMessageHint?.removeFromSuperview()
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
        contactTask?.cancel()
        contactTask = nil
        contact.show(name, path: nil)
        readTask?.cancel()
        updates?.cancel()
        updates = nil
        canMessage = false
        firstMessageHint?.removeFromSuperview()
        clearHistory()
        updateSend()
        if draftSaved {
            status.text = "Opening conversation…"
            status.isHidden = false
        }
    }
    override func refresh() {
        contactTask?.cancel()
        contactTask = Task { [weak self, id] in
            guard let user = try? await Cloud.shared.profile(id), user.id == id, !Task.isCancelled else { return }
            self?.contact.show(user.name, path: user.avatar)
        }
        if restoreDraft() {
            renderAttachment()
            updateSend()
        }
        music.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let stop = radio?.stopControl() { music.addArrangedSubview(stop) }
    }

    private func turnPage(older back: Bool) {
        guard !openingPage else { return }
        if back {
            guard let edge = thread.last, edge.created != nil else { return }
            boundaries.append(edge)
        } else if !boundaries.isEmpty {
            boundaries.removeLast()
        }
        beginPage()
    }

    private func returnToLatest() {
        boundaries.removeAll()
        beginPage()
    }

    private func beginPage() {
        firstMessageHint?.removeFromSuperview()
        readTask?.cancel()
        clearJump()
        openingPage = true
        failures = 0
        older.isEnabled = false
        newer.isEnabled = false
        status.text = "Loading messages…"
        status.isHidden = false
        startUpdates()
    }

    private func startUpdates() {
        guard viewIfLoaded?.window != nil, navigationController?.topViewController === self else { return }
        updates?.cancel()
        updates = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                if self?.view.window?.windowScene?.activationState == .foregroundActive,
                   self?.presentedViewController == nil {
                    await self?.read()
                }
                let interval = NetworkPolicy.delay(base:self?.browsingHistory == true ? 18 : 6, failures:self?.failures ?? 0)
                do { try await Task.sleep(for:.seconds(interval)) } catch { return }
            }
        }
    }
    private func read() async {
        guard owner == book.owner else { return }
        do {
            let update = try await cloud.thread(id, known:thread.map(\.id), before:boundaries.last)
            try Task.checkCancellation()
            guard viewIfLoaded?.window != nil, owner == book.owner,
                  UIApplication.shared.applicationState == .active else { return }
            let latest = update.merged(with: thread)
            let changedPage = openingPage
            openingPage = false
            failures = 0
            older.isEnabled = true
            newer.isEnabled = true
            older.isHidden = update.has_more != true
            newer.isHidden = !browsingHistory
            jump.isHidden = !browsingHistory
            marked.formIntersection(latest.map(\.id))
            if !sending, !outgoing.isEmpty, delivered(key, text: outgoing, in: latest) {
                finishDraft(key)
            }
            canMessage = update.can_send
            updateSend()
            let following = atLatest && !scroll.isTracking && !scroll.isDecelerating
            let firstPage = !refreshedOnce || changedPage
            let followLatest = firstPage || thread.isEmpty || following || sentMessage
            refreshedOnce = true
            if draftSaved {
                status.isHidden = canMessage
                status.text = canMessage ? nil : "Follow each other to send messages."
            }
            if latest.isEmpty, !browsingHistory, canMessage, draftSaved {
                if firstMessageHint == nil, let index = body.arrangedSubviews.firstIndex(of: history) {
                    let hint = emptyState("What’s your twist?", "Say hello or tap the cards below to share a question or invite a friend to watch.",
                                          art: "MatchPair", layout: .inline)
                    body.insertArrangedSubview(hint, at: index)
                    firstMessageHint = hint
                }
            } else { firstMessageHint?.removeFromSuperview() }
            if thread != latest || sentMessage || changedPage {
                let previousDivider = divider
                if firstPage || !latest.contains(where: { $0.id == divider }) {
                    divider = latest.last(where: { $0.author == id && $0.seen != true })?.id
                }
                sentMessage = false
                let previous = Dictionary(uniqueKeysWithValues: thread.map { ($0.id, $0) })
                let anchor = followLatest ? nil : history.arrangedSubviews.first {
                    $0.convert($0.bounds, to: scroll).maxY >= scroll.contentOffset.y
                }
                let anchorID = anchor.flatMap { visible in messageViews.first { $0.value === visible }?.key }
                let anchorTop = anchor.map { $0.convert($0.bounds, to: scroll).minY - scroll.contentOffset.y }
                if !followLatest, latest.contains(where: { $0.author == id && $0.seen != true && previous[$0.id] == nil }) {
                    offerLatest()
                }
                let retained = Set(latest.map(\.id))
                for (id, row) in messageViews where !retained.contains(id) {
                    row.removeFromSuperview()
                    messageViews[id] = nil
                }
                for (index, line) in latest.reversed().enumerated() {
                    if let row = messageViews[line.id], previous[line.id] == line, previousDivider == divider,
                       history.arrangedSubviews.indices.contains(index), history.arrangedSubviews[index] === row { continue }
                    messageViews[line.id]?.removeFromSuperview()
                    let row = messageBubble(line)
                    messageViews[line.id] = row
                    history.insertArrangedSubview(row, at: index)
                }
                thread = latest
                view.layoutIfNeeded()
                if firstPage, !browsingHistory, let divider, let unread = messageViews[divider] {
                    let y = unread.convert(unread.bounds, to:scroll).minY - 8
                    scroll.contentOffset.y = max(0, min(y, scroll.contentSize.height - scroll.bounds.height))
                } else if followLatest { scrollToLatest() }
                else if let anchorID, let current = messageViews[anchorID], let anchorTop,
                        current.superview === history, !scroll.isTracking, !scroll.isDecelerating {
                    let y = current.convert(current.bounds, to: scroll).minY - anchorTop
                    scroll.contentOffset.y = max(0, min(y, scroll.contentSize.height - scroll.bounds.height))
                }
            }
            markReadIfVisible()
        } catch {
            guard !Task.isCancelled else { return }
            if error is MemberUnavailable {
                endUnavailableConversation()
                return
            }
            failures += 1
            cloud.report("messages")
            canMessage = false
            firstMessageHint?.removeFromSuperview()
            updateSend()
            status.isHidden = false
            status.text = "Conversation unavailable. Retrying…"
            clearHistory()
        }
    }

    override func removeReportedItem(_ target: ReportTarget) -> Bool {
        guard target.kind == "message", target.author == id else { return false }
        updates?.cancel()
        readTask?.cancel()
        marked.remove(target.id)
        if divider == target.id { divider = nil }
        messageViews.removeValue(forKey: target.id)?.removeFromSuperview()
        thread.removeAll { $0.id == target.id }
        startUpdates()
        return true
    }

    private func clearHistory() {
        readTask?.cancel()
        refreshedOnce = false
        older.isHidden = true
        newer.isHidden = true
        jump.isHidden = true
        openingPage = false
        divider = nil
        marked.removeAll()
        boundaries.removeAll()
        history.arrangedSubviews.forEach { $0.removeFromSuperview() }
        clearJump()
        thread.removeAll()
        messageViews.removeAll()
    }

    private func endUnavailableConversation() {
        updates?.cancel()
        updates = nil
        canMessage = false
        updateSend()
        firstMessageHint?.removeFromSuperview()
        clearHistory()
        status.isHidden = false
        status.text = "This conversation is no longer available."
    }

    private func messageBubble(_ line: WallLine) -> UIView {
        let mine = line.author == cloud.user
        let parts = SocialInvite.split(line.body)
        let invitation = parts.attachment
        let bubble = Print.column([], gap: 5)
        if !parts.note.isEmpty || invitation == nil {
            let message = Print.text(parts.note, color: .ink)
            let note = Print.inset([message], on: mine ? .spearmint : .paper, pad: 12)
            if mine {
                bubble.addArrangedSubview(note)
            } else {
                let action = PrintAction(note, label: parts.note) { [weak self] in
                    self?.report(.message(line))
                }
                action.accessibilityHint = "Report this message"
                bubble.addArrangedSubview(action)
            }
            note.layer.cornerCurve = .continuous
            note.layer.cornerRadius = 17
            note.layer.maskedCorners = mine
                ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner]
                : [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        }
        if let choice = invitation {
            bubble.addArrangedSubview(PrintAction(choice.heading(inConversation: true), label: "Open " + choice.name) { [weak self] in
                switch choice {
                case .twist(let scene): self?.answer(scene)
                case .live(let walk): self?.push(LiveWalkPage(walk))
                case .room(let room, let track): self?.push(StationPage(room, track: track))
                case .color(let shade): self?.hunt(shade)
                }
            })
        }
        let stamp = LetterTime.label(line.created)
        let receipt = mine ? (line.seen == true ? "Read" : "Sent") : nil
        let details = [stamp, receipt].compactMap { $0 }.joined(separator: " · ")
        let stampLabel = Print.text(details, size: 13, weight: .medium, color: .printInk.withAlphaComponent(0.72))
        stampLabel.textAlignment = mine ? .right : .left
        if !mine {
            let report = Print.control("Report") { [weak self] in self?.report(.message(line)) }
            report.accessibilityLabel = invitation == nil ? "Report this message" : "Report this invitation"
            report.titleLabel?.font = UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: 14, weight: .semibold))
            report.setContentHuggingPriority(UILayoutPriority(760), for: .horizontal)
            let footer = Print.row([stampLabel, report], gap: 6, equal: false)
            footer.alignment = .center
            bubble.addArrangedSubview(footer)
        } else if !details.isEmpty {
            bubble.addArrangedSubview(stampLabel)
        }
        let lineView = Print.column([bubble], gap: 0)
        lineView.alignment = mine ? .trailing : .leading
        bubble.widthAnchor.constraint(lessThanOrEqualTo: lineView.widthAnchor, multiplier: 0.89).isActive = true
        if invitation != nil {
            bubble.widthAnchor.constraint(equalTo: lineView.widthAnchor, multiplier: 0.89).isActive = true
        }
        if line.id == divider {
            let label = Print.text("Unread messages", size:14, weight:.bold, color:.ink)
            label.textAlignment = .center
            let marker = Print.inset([label], on:.lemonade, pad:6)
            marker.layer.cornerRadius = 10
            return Print.column([marker,lineView], gap:10)
        }
        return lineView
    }

    private func offerLatest() {
        guard newMessages.arrangedSubviews.isEmpty else { return }
        let control = Print.control("New messages · Jump to latest", ink: .ink, fill: .lemonade) { [weak self] in
            self?.scrollToLatest()
            self?.markReadIfVisible()
        }
        control.titleLabel?.numberOfLines = 1
        control.titleLabel?.adjustsFontSizeToFitWidth = true
        newMessages.addArrangedSubview(control)
        newMessages.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: "New messages")
    }

    private func clearJump() {
        guard !newMessages.arrangedSubviews.isEmpty else { return }
        newMessages.arrangedSubviews.forEach { $0.removeFromSuperview() }
        newMessages.isHidden = true
    }

    private func visibleIncoming() -> Set<UUID> {
        guard !openingPage, failures == 0, !scroll.isTracking, !scroll.isDecelerating,
              owner == book.owner, viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive,
              navigationController?.topViewController === self, presentedViewController == nil,
              navigationController?.presentedViewController == nil, !working else { return [] }
        var covered = [CGRect]()
        #if SISI_RESERVED_REGIONS
        if #available(iOS 27.1, *) {
            for region in Array(view.reservedRegions(kind:.division)) + Array(view.reservedRegions(kind:.occlusion))
                where region.isActive { covered.append(region.frame) }
        }
        #endif
        let viewport = scroll.convert(scroll.bounds, to:view).intersection(view.safeAreaLayoutGuide.layoutFrame)
        return Set(thread.compactMap { line -> UUID? in
            guard line.author == id, line.seen != true, !marked.contains(line.id),
                  let row = messageViews[line.id], row.window != nil else { return nil }
            let bubble = line.id == divider ? ((row as? UIStackView)?.arrangedSubviews.last ?? row) : row
            return LetterVisibility.readable(row:bubble.convert(bubble.bounds,to:view), viewport:viewport,
                                             covered:covered) ? line.id : nil
        })
    }

    private func markReadIfVisible() {
        if atLatest && !browsingHistory { clearJump() }
        readTask?.cancel()
        let visible = visibleIncoming()
        guard !visible.isEmpty else { return }
        readTask = Task { [weak self] in
            do { try await Task.sleep(for:.milliseconds(400)) } catch { return }
            guard let self else { return }
            let ids = visible.intersection(visibleIncoming())
            guard !ids.isEmpty else { return }
            do {
                try await cloud.markRead(id, ids:Array(ids))
                if owner == book.owner { marked.formUnion(ids) }
            } catch is MemberUnavailable {
                if !Task.isCancelled { endUnavailableConversation() }
            } catch { if !Task.isCancelled { cloud.report("messages") } }
        }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { markReadIfVisible() }
    func scrollViewDidScrollToTop(_ scrollView: UIScrollView) { markReadIfVisible() }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { markReadIfVisible() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { markReadIfVisible() }
    }

    private func scrollToLatest() {
        clearJump()
        view.layoutIfNeeded()
        let edge = max(0, scroll.contentSize.height - scroll.bounds.height)
        scroll.setContentOffset(CGPoint(x: 0, y: edge), animated: false)
    }

    private func delivered(_ operation: UUID, text: String, in lines: [WallLine]) -> Bool {
        guard owner == book.owner, let sender = cloud.user else { return false }
        return lines.contains { $0.id == operation && $0.author == sender && $0.body == text }
    }

    private func finishDraft(_ operation: UUID) {
        guard owner == book.owner, key == operation else { return }
        if !restoreDraft() {
            draft.text = ""
            attached = nil
            key = UUID()
            storeDraft()
        }
        renderAttachment()
        updateSend()
    }

    private func send() {
        guard sendControl.isEnabled, owner == book.owner else { return }
        let text = outgoing
        guard (1...1000).contains(text.unicodeScalars.count) else { return }
        let operation = key
        performWork { [weak self] in
            guard let self, self.owner == self.book.owner else { return }
            self.sending = true
            self.updateSend()
            defer { self.sending = false; self.updateSend() }
            let person: Photographer
            do {
                person = try await self.cloud.rpc("person", ["id": self.id.uuidString])
            } catch is MemberUnavailable {
                self.endUnavailableConversation()
                return
            }
            guard person.following && person.follows && !person.blocked else {
                throw ServiceError("Follow each other before sending. Your message is still in the composer.")
            }
            guard self.owner == self.book.owner else { return }
            do {
                try await self.cloud.apply("send", ["id": self.id.uuidString, "key": operation.uuidString, "text": text])
            } catch let error where NetworkPolicy.transient(error) {
                self.cloud.report("messages")
                guard self.owner == self.book.owner, !Task.isCancelled else { return }
                guard let reply: ThreadUpdate = try? await self.cloud.rpc("thread", ["id": self.id.uuidString]),
                      self.delivered(operation, text: text, in: reply.lines) else {
                    throw ServiceError("Delivery is unconfirmed. Check the conversation before sending again.")
                }
            }
            guard self.owner == self.book.owner else { return }
            self.sentMessage = true
            self.finishDraft(operation)
            self.returnToLatest()
        }
    }
}
