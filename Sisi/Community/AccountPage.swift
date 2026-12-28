import UIKit
import WebKit

final class AccountPage: WalkPage {
    var inboxAfterSignIn = false
    var invitationAfterSignIn: SocialInvite?

    private static let paper = UIColor(named: "LaunchPaper") ?? .paper
    private static let navy = Shade(rgb: 0x102A47).color
    private static let preparingTitle = "Preparing sign-in"
    private static let buttonTitle = "Sign in with one tap"
    override var stock: UIColor { cloud.user == nil ? Self.paper : .peachPaper }
    override var preferredStatusBarStyle: UIStatusBarStyle {
        cloud.user == nil ? .darkContent : super.preferredStatusBarStyle
    }

    private var agreed = false
    private var submitting = false
    private var options: LoginOptions?
    private var fetchingOptions = false
    private var returningByEmail = false
    private var usingEmail: Bool { options?.mode == .email || (returningByEmail && options?.emailAvailable == true) }
    private var registering = false
    private let fields = Print.column([], gap: 10)
    private let accountSwitch = Print.column([], gap: 8)
    private let headline = Print.display("Watch. Vote. Laugh together.", size: 21, color: AccountPage.navy)
    private lazy var email = loginField("Email address", type: .username)
    private lazy var password = loginField("Password", type: .password)
    private lazy var confirmation = loginField("Confirm password", type: .newPassword)
    private let check = Print.text("", size: 15, weight: .bold, color: AccountPage.paper)
    private let feedback = Print.text("", size: 15, weight: .medium, color: Shade(rgb: 0x9C2E12).color)
    private let actionTitle = Print.text(AccountPage.preparingTitle, size: 19, weight: .bold, color: .white)
    private let signingDots = SisiDots()
    private var portraitConstraints: [NSLayoutConstraint] = []
    private var emailConstraints: [NSLayoutConstraint] = []
    private var landscapeConstraints: [NSLayoutConstraint] = []
    private var currentConstraints: [NSLayoutConstraint] = []
    private weak var streetImage: UIImageView?
    private var compactScene = false
    private var consentControl: UIButton?
    private var submitControl: UIButton?
    private var agreementLayout: ((CGFloat) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        if let id = cloud.user { showAccount(id) }
        else {
            showSignIn()
            loadOptions()
        }
    }

    func refreshLoginOptions() {
        guard viewIfLoaded?.window != nil, submitControl != nil else { return }
        loadOptions()
    }

    private func loadOptions(afterRejection: Bool = false) {
        guard !fetchingOptions, !submitting, cloud.user == nil, !cloud.deletingAccount else { return }
        fetchingOptions = true
        view.endEditing(true)
        scroll.isUserInteractionEnabled = false
        let launch = SisiLaunchView(frame: view.bounds)
        view.addSubview(launch)
        launch.waitForLoginOptions()
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.fetchingOptions = false
                self.scroll.isUserInteractionEnabled = true
            }
            var issue: String?
            do {
                if try self.cloud.restoreSessionIfNeeded() {
                    launch.removeFromSuperview()
                    CityWallet.shared.accountChanged()
                    self.reset()
                    return
                }
                guard self.cloud.configured, SitePage.base != nil else { throw LoginIssue.unavailable }
                let next = try await self.cloud.loginOptions()
                if next != self.options {
                    let methodChanged = self.options != nil && self.options?.mode != next.mode
                    self.returningByEmail = false
                    self.agreed = false
                    self.refreshAgreement()
                    self.options = next
                    self.showLoginForm()
                    if afterRejection || methodChanged {
                        issue = "Sign-in has changed. Check the box again to continue."
                    }
                } else if afterRejection {
                    issue = "This sign-in option is unavailable right now. Try again later."
                }
            } catch {
                self.options = nil
                self.agreed = false
                self.refreshAgreement()
                self.showLoginForm()
                switch error {
                case LoginIssue.unavailable:
                    issue = "Sign-in is unavailable right now. Try again later."
                case let error as ServiceError:
                    issue = error.localizedDescription
                default:
                    issue = "Couldn’t load sign-in. Check your connection and try again."
                }
            }
            if let issue { self.showFeedback(issue) }
            self.view.layoutIfNeeded()
            launch.reveal(self.entryMark)
        }
    }

    private func loginField(_ placeholder: String, type: UITextContentType) -> UITextField {
        let field = Print.field(placeholder)
        field.textContentType = type
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        if type == .username {
            field.keyboardType = .emailAddress
            field.returnKeyType = .next
            field.addAction(UIAction { [weak self] _ in self?.password.becomeFirstResponder() }, for: .editingDidEndOnExit)
        } else {
            field.isSecureTextEntry = true
            field.addAction(UIAction { [weak self, weak field] _ in
                guard let self else { return }
                if self.registering, field === self.password { self.confirmation.becomeFirstResponder() }
                else { self.signIn() }
            }, for: .editingDidEndOnExit)
        }
        return field
    }

    private func showLoginForm(create: Bool = false) {
        view.endEditing(true)
        if !fields.arrangedSubviews.isEmpty {
            password.text = nil
            confirmation.text = nil
            if !usingEmail { email.text = nil }
        }
        registering = create && options?.canRegister == true
        feedback.isHidden = true
        for stack in [fields, accountSwitch] {
            stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            stack.isHidden = false
        }
        if usingEmail {
            headline.text = registering ? "Create your account" : "Sign in to Sisi"
            password.textContentType = registering ? .newPassword : .password
            password.returnKeyType = registering ? .next : .go
            fields.addArrangedSubview(email)
            fields.addArrangedSubview(password)
            if registering { fields.addArrangedSubview(confirmation) }
            if !registering {
                accountSwitch.addArrangedSubview(Print.link("Forgot password?", ink: Self.navy) { [weak self] in
                    guard let self, !self.submitting, !self.fetchingOptions else { return }
                    let page = AccountAccessPage()
                    page.initialAddress = self.email.text ?? ""
                    page.onReset = { [weak self] address in
                        self?.email.text = address
                        self?.password.text = nil
                    }
                    self.push(page)
                })
            }
            if options?.canRegister == true {
                let label = registering ? "Back to email sign-in" : "Create an account"
                accountSwitch.addArrangedSubview(Print.control(label, ink: Self.navy) { [weak self] in
                    guard let self, !self.submitting, !self.fetchingOptions else { return }
                    self.showLoginForm(create: !self.registering)
                })
            }
        } else {
            headline.text = "Watch. Vote. Laugh together."
        }
        if options?.mode == .oneTap, options?.emailAvailable == true {
            let label = returningByEmail ? "Back to one tap" : "Already have an email account?"
            accountSwitch.addArrangedSubview(Print.control(label, ink: Self.navy) { [weak self] in
                guard let self, !self.submitting, !self.fetchingOptions else { return }
                self.returningByEmail.toggle()
                self.agreed = false
                self.refreshAgreement()
                self.showLoginForm()
            })
        }
        fields.isHidden = fields.arrangedSubviews.isEmpty
        accountSwitch.isHidden = accountSwitch.arrangedSubviews.isEmpty
        setSigningIn(false)
        scroll.setContentOffset(.zero, animated: false)
        updateLoginLayout()
        view.setNeedsLayout()
    }

    private func showSignIn() {
        scroll.alwaysBounceVertical = false
        scroll.showsVerticalScrollIndicator = false
        body.spacing = 0

        let mark = SisiPrint(side: 88, tilt: -0.065)
        entryMark = mark
        let mount = UIView()
        mount.addSubview(mark)
        mark.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            mark.centerXAnchor.constraint(equalTo: mount.centerXAnchor),
            mark.bottomAnchor.constraint(equalTo: mount.bottomAnchor)
        ])
        headline.textAlignment = .center
        let identity = Print.column([mount, headline], gap: 16)

        actionTitle.textAlignment = .center
        signingDots.isHidden = true
        let caption = Print.row([actionTitle, signingDots], gap: 6, equal: false)
        caption.alignment = .center
        let face = Print.inset([caption], on: Self.navy, pad: 16)
        face.alignment = .center
        let button = PrintAction(face, label: Self.preparingTitle) { [weak self] in self?.signIn() }
        button.isEnabled = false
        face.layer.cornerRadius = 29
        face.layer.cornerCurve = .continuous
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 58).isActive = true
        submitControl = button
        feedback.textAlignment = .center
        feedback.isHidden = true
        let consent = agreement()
        let actions = Print.column([fields, button, consent, feedback, accountSwitch], gap: 8)
        actions.setCustomSpacing(14, after: fields)
        actions.setCustomSpacing(2, after: consent)
        fields.isHidden = true
        accountSwitch.isHidden = true

        let top = UIView()
        let middle = UIView()
        let bottom = UIView()
        let controls = Print.column([actions], gap: 0)
        controls.alignment = .center
        let fillWidth = actions.widthAnchor.constraint(equalTo: controls.widthAnchor)
        fillWidth.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([fillWidth, actions.widthAnchor.constraint(lessThanOrEqualToConstant: 408)])
        let panel = Print.column([top, identity, middle, controls, bottom], gap: 0)
        let street = UIView()
        body.addArrangedSubview(street)
        body.addArrangedSubview(panel)
        let fill = body.heightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.heightAnchor, constant: -32)
        fill.priority = UILayoutPriority(730)
        NSLayoutConstraint.activate([
            fill,
            middle.heightAnchor.constraint(greaterThanOrEqualToConstant: 22),
            bottom.heightAnchor.constraint(equalTo: middle.heightAnchor, multiplier: 0.5)
        ])
        placeStreet(in: street, mount: mount, top: top, middle: middle)
    }

    private func placeStreet(in space: UIView, mount: UIView, top: UIView, middle: UIView) {
        let scene = UIImageView(image: UIImage(named: "WelcomeStreet"))
        streetImage = scene
        scene.translatesAutoresizingMaskIntoConstraints = false
        scene.contentMode = .scaleAspectFill
        scene.clipsToBounds = true
        scene.isAccessibilityElement = false
        scene.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        scene.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        scroll.insertSubview(scene, at: 0)
        let content = scroll.contentLayoutGuide
        let sky = scene.topAnchor.constraint(equalTo: content.topAnchor)
        sky.priority = UILayoutPriority(500)
        let focalArea = space.heightAnchor.constraint(greaterThanOrEqualTo: scene.widthAnchor, constant: -12)
        focalArea.priority = UILayoutPriority(700)
        let aspect = scene.heightAnchor.constraint(equalTo: scene.widthAnchor, multiplier: 1402.0 / 1122.0)
        aspect.priority = UILayoutPriority(680)
        portraitConstraints = [
            sky, focalArea, aspect,
            space.heightAnchor.constraint(greaterThanOrEqualToConstant: 154),
            mount.heightAnchor.constraint(equalToConstant: 72),
            top.heightAnchor.constraint(equalToConstant: 0),
            scene.leftAnchor.constraint(equalTo: artwork.leftAnchor),
            scene.rightAnchor.constraint(equalTo: artwork.rightAnchor),
            scene.topAnchor.constraint(lessThanOrEqualTo: content.topAnchor),
            scene.bottomAnchor.constraint(equalTo: space.bottomAnchor)
        ]
        let skyline = scene.heightAnchor.constraint(equalTo: scene.widthAnchor, multiplier: 0.95)
        skyline.priority = UILayoutPriority(700)
        emailConstraints = [
            skyline,
            space.heightAnchor.constraint(greaterThanOrEqualToConstant: 105),
            mount.heightAnchor.constraint(equalToConstant: 67),
            top.heightAnchor.constraint(equalToConstant: 0),
            scene.topAnchor.constraint(equalTo: content.topAnchor),
            scene.leadingAnchor.constraint(equalTo: artwork.leadingAnchor),
            scene.trailingAnchor.constraint(equalTo: artwork.trailingAnchor),
            scene.bottomAnchor.constraint(equalTo: space.bottomAnchor)
        ]
        landscapeConstraints = [
            mount.heightAnchor.constraint(equalToConstant: 120),
            top.heightAnchor.constraint(equalTo: middle.heightAnchor, multiplier: 0.65),
            space.widthAnchor.constraint(equalTo: body.widthAnchor, multiplier: 0.42),
            scene.leadingAnchor.constraint(equalTo: artwork.leadingAnchor),
            scene.trailingAnchor.constraint(equalTo: space.trailingAnchor),
            scene.topAnchor.constraint(equalTo: content.topAnchor),
            scene.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ]
        currentConstraints = portraitConstraints
        NSLayoutConstraint.activate(currentConstraints)
    }

    private func agreement() -> UIView {
        check.textAlignment = .center
        check.adjustsFontForContentSizeCategory = false
        check.font = .systemFont(ofSize: 14, weight: .bold)
        check.layer.cornerRadius = 6
        check.layer.borderWidth = 1.5
        check.layer.borderColor = Self.navy.withAlphaComponent(0.65).cgColor
        check.clipsToBounds = true
        let side: CGFloat = 20
        check.widthAnchor.constraint(equalToConstant: side).isActive = true
        check.heightAnchor.constraint(equalTo: check.widthAnchor).isActive = true
        let label = Print.text("I agree to the", size: 14, color: Self.navy)
        let caption = Print.row([check, label], gap: 7, equal: false)
        caption.alignment = .center
        let toggle = PrintAction(caption, label: "I agree to the Terms and Privacy Policy") { [weak self] in
            guard let self else { return }
            self.agreed.toggle()
            if self.options != nil { self.feedback.isHidden = true }
            self.refreshAgreement()
        }
        consentControl = toggle
        refreshAgreement()
        let terms = siteLink("Terms", .terms, ink: Self.navy)
        let privacy = siteLink("Privacy Policy", .privacy, ink: Self.navy)
        for link in [terms, privacy] {
            link.titleLabel?.font = UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: 14, weight: .semibold))
            if let title = link.currentTitle {
                link.setAttributedTitle(NSAttributedString(string: title, attributes: [
                    .underlineStyle: NSUnderlineStyle.single.rawValue
                ]), for: .normal)
            }
            link.accessibilityTraits = .link
        }
        let and = Print.text("&", size: 14, color: Self.navy)
        and.isAccessibilityElement = false
        let links = Print.row([terms, and, privacy], gap: 5, equal: false)
        links.alignment = .center
        let row = Print.row([toggle, links], gap: 5, equal: false)
        row.alignment = .center
        let wrapper = Print.column([row], gap: 0)
        wrapper.alignment = .center

        let inset = side + caption.spacing
        let toggleWidth = toggle.widthAnchor.constraint(equalToConstant: inset + ceil(label.intrinsicContentSize.width))
        toggleWidth.priority = UILayoutPriority(999)
        toggleWidth.isActive = true
        agreementLayout = { available in
            let limit = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            let captionWidth = inset + ceil(label.sizeThatFits(limit).width)
            let titles = [terms, privacy].reduce(CGFloat.zero) { total, link in
                total + max(44, ceil(link.titleLabel?.sizeThatFits(limit).width ?? 0))
            }
            let linkWidth = titles + ceil(and.sizeThatFits(limit).width) + 2 * links.spacing
            let width = min(available, captionWidth)
            if toggleWidth.constant != width { toggleWidth.constant = width }
            let stack = captionWidth + row.spacing + linkWidth > available
            let split = linkWidth > available
            if (row.axis == .vertical) != stack { row.axis = stack ? .vertical : .horizontal }
            if and.isHidden != split {
                links.axis = split ? .vertical : .horizontal
                and.isHidden = split
            }
        }
        return wrapper
    }

    private func refreshAgreement() {
        check.text = agreed ? "✓" : ""
        check.backgroundColor = agreed ? Self.navy : .clear
        consentControl?.accessibilityValue = agreed ? "Checked" : "Unchecked"
        consentControl?.accessibilityTraits = agreed ? [.button, .selected] : .button
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateLoginLayout()
    }

    private func updateLoginLayout() {
        guard let button = submitControl, body.bounds.width > 0 else { return }
        let sideBySide = body.bounds.width >= 500 && body.bounds.width > view.safeAreaLayoutGuide.layoutFrame.height
        let compact = usingEmail && !sideBySide && view.bounds.height < 780
        if compact != compactScene {
            compactScene = compact
            streetImage?.image = UIImage(named: compact ? "CityPrints" : "WelcomeStreet")
        }
        let next = sideBySide ? landscapeConstraints : (usingEmail ? emailConstraints : portraitConstraints)
        if currentConstraints != next {
            NSLayoutConstraint.deactivate(currentConstraints)
            body.axis = sideBySide ? .horizontal : .vertical
            body.spacing = sideBySide ? 24 : 0
            currentConstraints = next
            NSLayoutConstraint.activate(currentConstraints)
        }
        if button.bounds.width > 0 { agreementLayout?(button.bounds.width) }
    }

    private func showFeedback(_ message: String) {
        feedback.text = message
        feedback.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: message)
        if view.window != nil {
            view.layoutIfNeeded()
            ensureVisible(feedback)
        }
    }

    private func changeSession(_ change: @escaping @MainActor () async throws -> Void) async throws {
        let pop = navigationController?.interactivePopGestureRecognizer
        let restorePop = pop?.isEnabled == true
        view.isUserInteractionEnabled = false
        pop?.isEnabled = false
        defer {
            view.isUserInteractionEnabled = true
            if restorePop { pop?.isEnabled = true }
        }
        try await change()
        CityWallet.shared.accountChanged()
        reset()
    }

    private func signIn() {
        guard !submitting, !fetchingOptions, cloud.user == nil,
              navigationController?.topViewController === self,
              navigationController?.transitionCoordinator == nil else { return }
        guard let options else { loadOptions(); return }
        view.endEditing(true)
        guard agreed else {
            showFeedback("Check the box to agree before signing in.")
            return
        }
        let request: SignInRequest
        if usingEmail {
            guard !registering || options.canRegister else { loadOptions(); return }
            let address = (email.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = address.split(separator: "@", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty,
                  address.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
                showFeedback("Enter a valid email address.")
                return
            }
            guard let secret = password.text, !secret.isEmpty else {
                showFeedback("Enter your password.")
                return
            }
            if registering && secret.count < 8 {
                showFeedback("Choose a password with at least 8 characters.")
                return
            }
            if registering && secret != confirmation.text {
                showFeedback("The passwords don’t match.")
                return
            }
            request = .email(address: address, password: secret, register: registering)
        } else {
            request = .oneTap
        }
        feedback.isHidden = true
        setSigningIn(true)
        UIAccessibility.post(notification: .announcement, argument: actionTitle.text)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.changeSession { try await self.cloud.signIn(request) }
            } catch LoginIssue.changed, LoginIssue.unavailable {
                self.setSigningIn(false)
                self.loadOptions(afterRejection: true)
            } catch LoginIssue.confirmationRequired {
                self.showLoginForm()
                self.showFeedback("Check your inbox for a confirmation link, then sign in.")
            } catch {
                self.cloud.report("signin")
                self.setSigningIn(false)
                self.showFeedback(error.localizedDescription)
            }
        }
    }

    private func setSigningIn(_ active: Bool) {
        submitting = active
        signingDots.isHidden = !active
        if active { actionTitle.text = registering ? "Creating account" : "Signing in" }
        else if options == nil { actionTitle.text = "Retry" }
        else if usingEmail { actionTitle.text = registering ? "Create account" : "Sign in with email" }
        else { actionTitle.text = Self.buttonTitle }
        submitControl?.isEnabled = !active
        submitControl?.accessibilityLabel = actionTitle.text
    }

    private let profileSlot = Print.column([], gap: 0)
    private let albumSlot = Print.column([], gap: 0)
    private var profileRequest: Task<Void, Never>?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if cloud.user != nil { updateAccountAccess() }
        guard let id = cloud.user, profileSlot.superview != nil else { return }
        updateBookCover()
        profileRequest?.cancel()
        profileSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
        profileSlot.addArrangedSubview(Print.loading("Opening profile"))
        profileRequest = Task { [weak self] in
            guard let self else { return }
            do {
                let person = try await cloud.profile(id)
                guard !Task.isCancelled, cloud.user == id else { return }
                let note = person.pendingAvatar == nil ? "View profile · " + id.friendCode : "Photo under review"
                let intro = identity(person, note: note, size: 80, textColor: .printInk)
                let button = PrintAction(intro, label: person.name, detail: note) { [weak self] in
                    self?.push(ProfilePage(id))
                }
                profileSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
                profileSlot.addArrangedSubview(button)
            } catch {
                guard !Task.isCancelled, cloud.user == id else { return }
                profileSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
                profileSlot.addArrangedSubview(Print.control("Open my profile") { [weak self] in
                    self?.push(ProfilePage(id))
                })
            }
        }
    }

    private func updateBookCover() {
        albumSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let total = book.walks.reduce(0) { $0 + $1.finds.count }
        let caption: String
        if book.failed { caption = "Reopen your collection" }
        else if total == 0 { caption = "Start your collection" }
        else { caption = total == 1 ? "1 photo" : "\(total.formatted()) photos" }
        let title = Print.display("My book", size: 26, design: .serif)
        let detail = Print.text(caption, size: 15, weight: .medium, color: .printInk.withAlphaComponent(0.8))
        let label = Print.column([title, detail], gap: 4)
        let cover = Print.sideBySide(label, art: "PocketBook", width: 52)
        let face = Print.column([cover], gap: 10)
        if total >= 3 {
            let latest = book.walks.lazy.flatMap { $0.finds.reversed() }.prefix(3)
            let shots: [UIView] = latest.compactMap { find in
                guard let image = self.book.preview(find, pixels: 360) else { return nil }
                let shot = Print.art(image, ratio: 1)
                shot.layer.cornerRadius = 10
                return shot
            }
            if shots.count == 3 { face.addArrangedSubview(Print.row(shots, gap: 5)) }
        }
        let album = PrintAction(face, label: "My book", detail: caption) { [weak self] in
            self?.push(BookPage())
        }
        face.layer.cornerRadius = 0
        albumSlot.addArrangedSubview(album)
    }

    private func showAccount(_ id: UUID) {
        if homeSection == nil { header("Account") }
        else { addCover(Print.panorama("CityPrints", fullWidth: true), showsBack: false) }
        let edit = Print.control("Edit", ink: .ink, fill: .lemonade) { [weak self] in
            guard let self, self.cloud.user == id else { return }
            self.push(ProfilePage(id, editing: true))
        }
        edit.accessibilityLabel = "Edit profile"
        edit.setContentHuggingPriority(UILayoutPriority(765), for: .horizontal)
        let account = adaptive([profileSlot, edit], minimum: 144, equal: false)
        let connections = adaptive([
            Print.control("Friends") { [weak self] in self?.push(PeoplePage(.friends)) },
            Print.control("Following") { [weak self] in self?.push(PeoplePage(.following)) },
            Print.control("Followers") { [weak self] in self?.push(PeoplePage(.followers)) }
        ], minimum: 92)
        connections.spacing = 6
        let profile = Print.column([account, connections], gap: 6)
        body.addArrangedSubview(profile)
        body.addArrangedSubview(albumSlot)
        body.addArrangedSubview(Print.quickLink("Liked moments", art: "Prints", on: .pool) { [weak self] in
            let page = WallPage()
            page.likedOnly = true
            self?.push(page)
        })
        body.addArrangedSubview(openWalletButton())
        body.addArrangedSubview(Print.display("Privacy & safety", size: 23))
        let safety = Print.inset([
            Print.link("Blocked people", ink: .ink) { [weak self] in self?.push(BlockedPage()) },
            Print.link("My reports", ink: .ink) { [weak self] in self?.push(ReportHistoryPage()) },
            Print.link("Community guidelines", ink: .ink) { [weak self] in
                self?.notice("Community guidelines", """
                Share only work you have permission to post. Keep faces, voices, home addresses and license plates private unless you have permission.

                No harassment, hate, threats, sexual content, exploitation, impersonation or spam.

                Tap a room message to report or block. Use More on a post or in a conversation, or open a person’s profile. You can also report a photo, clip, comment, message or invitation directly.

                Reporting content hides it from you. Reporting a profile stops contact between both accounts. Manage blocks in Me under Blocked people. Unblocking won’t withdraw a report.

                For safety concerns, email \(SitePage.support).
                """, confirm: "Copy support email", dismissTitle: "Close") { UIPasteboard.general.string = SitePage.support }
            },
            siteLink("Privacy policy", .privacy, ink: .ink),
            siteLink("Terms of use", .terms, ink: .ink),
            siteLink("About Sisi", .home, ink: .ink),
            Print.link("Contact support", ink: .ink) { [weak self] in
                self?.notice("Email Sisi", SitePage.support, confirm: "Copy email") {
                    UIPasteboard.general.string = SitePage.support
                }
            }
        ], on: .paper, pad: 10, gap: 2)
        safety.layer.cornerRadius = 16
        safety.arrangedSubviews.compactMap { $0 as? UIButton }.forEach { $0.contentHorizontalAlignment = .leading }
        body.addArrangedSubview(safety)
        body.addArrangedSubview(Print.display("Account", size: 23))
        body.addArrangedSubview(accessSlot)
        body.addArrangedSubview(adaptive([
            Print.control("Sign out") { [weak self] in self?.exitAccount(false) },
            Print.control("Delete account", ink: .removalInk) { [weak self] in self?.exitAccount(true) }
        ], minimum: 135))
    }

    private let accessSlot = Print.column([], gap: 10)

    private func updateAccountAccess() {
        accessSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if cloud.isDeviceAccount {
            accessSlot.addArrangedSubview(Print.text("Link an email to keep your friends, posts and coins when you sign in on another phone. Signing out before linking ends access permanently.", size: 15))
            accessSlot.addArrangedSubview(Print.control(cloud.linkingEmail == nil ? "Link an email" : "Finish linking email", ink: .ink, fill: .lemonade) { [weak self] in
                guard let self, let owner = self.cloud.user else { return }
                let page = AccountAccessPage()
                page.purpose = .link(owner)
                page.initialAddress = self.cloud.linkingEmail ?? ""
                self.push(page)
            })
        } else if let address = cloud.accountEmail {
            accessSlot.addArrangedSubview(Print.text(address, size: 15, weight: .semibold))
            accessSlot.addArrangedSubview(Print.control("Change password") { [weak self] in
                guard let self, let owner = self.cloud.user else { return }
                let page = AccountAccessPage()
                page.purpose = .change(owner)
                page.initialAddress = address
                self.push(page)
            })
        }
    }

    private func reset() {
        (navigationController as? WalkNavigation)?.forgetSections()
        var next: [UIViewController] = [WalkNavigation.startPage()]
        if cloud.user != nil, inboxAfterSignIn {
            next.append(InboxPage(invite: invitationAfterSignIn))
        }
        navigationController?.setViewControllers(next, animated: true)
    }

    private func exitAccount(_ delete: Bool) {
        guard let owner = cloud.user else { return }
        let wallet = CityWallet.shared
        guard !wallet.settling else {
            notice("Finishing up", "Wait for your coin request to finish before leaving this account.")
            return
        }
        let expired = cloud.sessionExpired
        if !delete && !expired && !wallet.canSignOut {
            notice("Check purchases first", "Confirm your balance and resolve outstanding purchases before signing out.",
                   confirm: "Open City Coins") { [weak self] in self?.push(CoinPage()) }
            return
        }
        let explanation: String
        if delete {
            explanation = "This permanently removes your profile, saved rooms, posts and conversations. Your book, palettes and scores on this phone will also be erased. You can follow the progress here."
        } else if !cloud.isDeviceAccount {
            explanation = (expired ? "Your session expired. " : "") +
                "Your posts and coins stay with this account. Use the same email and password to return. One tap creates a separate account."
        } else if expired {
            explanation = "Your session expired. We can’t verify your balance. Signing out permanently ends access to this book, messages and coins. Your posts will stay online. For missing purchases or data removal, contact \(SitePage.support) before leaving."
        } else {
            explanation = "You’ll permanently lose access to this account, including its book and messages. Your posts will stay online. To remove your data, cancel and choose Delete account."
        }
        let shownBalance = wallet.balance
        let shownSandbox = wallet.sandbox
        let balance = shownBalance.map { " Your last known balance is \($0.formatted()) coins." } ?? ""
        let pending = wallet.needsDelivery || wallet.hasApprovalRequest || wallet.needsVerification
        let permanent = delete || cloud.isDeviceAccount
        let warning = balance + (pending ? " A purchase may still be waiting for approval or delivery. Check purchases in City Coins first." : "")
            + (permanent ? " You’ll lose access to this account’s coins, unlocks and any purchases still awaiting delivery." : "")
        notice(delete ? "Delete your account?" : (expired ? "Leave expired account?" : "Sign out?"), explanation + warning,
               confirm: delete ? "Delete permanently" : (permanent ? "Sign out permanently" : "Sign out")) { [weak self] in
            self?.performWork(delete ? "Deleting account…" : "Signing out…") { [weak self] in
                guard let self, self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
                guard !wallet.settling else { throw ServiceError("Please wait for your coin request to finish.") }
                if !delete && !expired {
                    await wallet.reconcile(owner)
                    guard wallet.canSignOut else {
                        throw ServiceError("Wait for your purchases to finish checking before signing out.")
                    }
                }
                guard self.cloud.user == owner, self.navigationController?.topViewController === self,
                      self.presentedViewController == nil, !Task.isCancelled else { return }
                guard wallet.balance == shownBalance, wallet.sandbox == shownSandbox,
                      (wallet.needsDelivery || wallet.hasApprovalRequest || wallet.needsVerification) == pending else {
                    self.notice("Your wallet changed", "Review the latest balance and purchase status in City Coins before leaving this account.",
                                confirm: "Open City Coins") { [weak self] in self?.push(CoinPage()) }
                    return
                }
                try await self.changeSession { try await self.cloud.leave(deleting: delete, expiredSession: expired) }
            }
        }
    }
}

final class AccountAccessPage: WalkPage {
    enum Purpose {
        case recover, link(UUID), change(UUID)

        var heading: String {
            switch self {
            case .recover: return "Sign-in help"
            case .link: return "Link an email"
            case .change: return "Change password"
            }
        }

        var instructions: String {
            switch self {
            case .recover: return "Still signed in on another phone? Change your password in Me. Otherwise, request a reset link for your email account."
            case .link: return "Use an email you own that isn’t on another Sisi account. Your profile, chats and coins stay together."
            case .change: return "Choose a new password for this email account. You’ll use it next time you sign in."
            }
        }
    }

    var purpose = Purpose.recover
    var initialAddress = ""
    var onReset: ((String) -> Void)?
    private let email = Print.field("Email address")
    private let password = Print.field("New password")
    private let confirmation = Print.field("Repeat new password")
    private var sentAt: Date?
    private let fields = Print.column([], gap: 10)
    private let hint = Print.text("", size: 15, weight: .medium)
    override var stock: UIColor { .peachPaper }
    override func allowsBackNavigation() -> Bool { !working }

    override func viewDidLoad() {
        super.viewDidLoad()
        header(purpose.heading)
        let intro = Print.inset([Print.sideBySide(Print.text(purpose.instructions, color: .ink), art: "Detective", width: 58)],
                                on: .paper, pad: 16, gap: 8)
        intro.layer.cornerRadius = 18
        body.addArrangedSubview(intro)
        body.addArrangedSubview(fields)
        email.text = initialAddress
        email.keyboardType = .emailAddress
        email.autocapitalizationType = .none
        email.autocorrectionType = .no
        email.textContentType = .username
        if case .change = purpose {
            fields.addArrangedSubview(Print.text(initialAddress, weight: .semibold))
        } else {
            fields.addArrangedSubview(email)
        }
        let label: String
        if case .recover = purpose {
            label = "Send reset link"
        } else {
            label = purpose.heading
            fields.addArrangedSubview(Print.text("Use at least 8 characters.", size: 15))
            for field in [password, confirmation] {
                field.isSecureTextEntry = true
                field.textContentType = .newPassword
                field.autocorrectionType = .no
                field.autocapitalizationType = .none
                fields.addArrangedSubview(field)
            }
        }
        hint.isHidden = true
        fields.addArrangedSubview(hint)
        fields.addArrangedSubview(Print.control(label, ink: .ink, fill: .lemonade) { [weak self] in self?.submit() })
        body.addArrangedSubview(Print.link("Contact support", ink: .ink) { [weak self] in
            self?.notice("Account help", "Email " + SitePage.support + " about your account. Never send a password or reset link.",
                         confirm: "Copy email") { UIPasteboard.general.string = SitePage.support }
        })
    }

    private func explain(_ message: String) {
        hint.text = message
        hint.isHidden = false
        view.layoutIfNeeded()
        ensureVisible(hint)
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func submit() {
        guard !working else { return }
        view.endEditing(true)
        let address = (email.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty,
              address.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            explain("Enter a valid email address.")
            return
        }
        if case .recover = purpose {
            if let sentAt, Date().timeIntervalSince(sentAt) < 60 {
                explain("Wait a minute before requesting another link. Check your spam folder too.")
                return
            }
            save(address, "")
            return
        }
        guard let secret = password.text, secret.count >= 8 else {
            explain("Enter at least 8 characters.")
            return
        }
        guard secret == confirmation.text else { explain("The passwords don’t match."); return }
        if case .link = purpose {
            notice("Check your email address", "Link this account to \(address)? A typo could lock you out of your account.",
                   confirm: "Link this email") { [weak self] in self?.save(address, secret) }
        } else {
            save(address, secret)
        }
    }

    private func save(_ address: String, _ secret: String) {
        performWork("Updating account") { [weak self] in
            guard let self else { return }
            self.fields.isUserInteractionEnabled = false
            defer { self.fields.isUserInteractionEnabled = true }
            switch self.purpose {
            case .recover:
                try await self.cloud.requestReset(address)
                self.sentAt = Date()
                self.onReset?(address)
                self.explain("If this address has an email account, look for a link to change its password. If it doesn’t arrive, check spam or contact support.")
                return
            case .link(let owner):
                do {
                    try await self.cloud.linkEmail(owner: owner, address: address, password: secret)
                } catch LoginIssue.confirmationRequired {
                    self.explain("Finish the email change from your inbox, then tap Link an email again here. Stay signed in until you finish.")
                    return
                }
            case .change(let owner):
                try await self.cloud.changePassword(owner: owner, password: secret)
            }
            self.password.text = nil
            self.confirmation.text = nil
            self.clear()
            self.header(self.purpose.heading)
            let done = Print.control("Done", ink: .ink, fill: .lemonade) { [weak self] in self?.pop() }
            self.body.addArrangedSubview(self.emptyState("You’re all set", "Next time, sign in with \(address) and your new password.",
                                                         art: "MatchPair", layout: .section, action: done))
            self.successFeedback()
        }
    }
}

final class ReportHistoryPage: WalkPage {
    private let history = Print.column([], gap: 12)
    private var request: Task<Void, Never>?
    override var stock: UIColor { .peachPaper }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("My reports")
        body.addArrangedSubview(Print.text("Your latest 40 reports. We keep decisions about other accounts private.", size: 15))
        body.addArrangedSubview(history)
        reload()
    }

    private func reload() {
        guard request == nil, let owner = cloud.user else { return }
        history.arrangedSubviews.forEach { $0.removeFromSuperview() }
        history.addArrangedSubview(Print.loading("Checking reports"))
        request = Task { [weak self] in
            defer { self?.request = nil }
            do {
                let items = try await Cloud.shared.reportUpdates()
                guard let self, self.cloud.user == owner, !Task.isCancelled else { return }
                self.history.arrangedSubviews.forEach { $0.removeFromSuperview() }
                if items.isEmpty {
                    self.history.addArrangedSubview(self.emptyState("No reports yet", "Reports you send appear here.",
                                                                   art: "Detective", layout: .section))
                }
                for item in items {
                    let status = item.resolved == nil ? "In review" : "Reviewed"
                    let time = LetterTime.label(item.created) ?? item.created
                    let category = item.kind.replacingOccurrences(of: "_", with: " ").capitalized
                    let card = Print.inset([
                        Print.text(category + " · " + status, weight: .bold),
                        Print.text(item.reason),
                        Print.text(time, size: 14)
                    ], on: item.resolved == nil ? .paper : .spearmint, pad: 16, gap: 6)
                    card.layer.cornerRadius = 18
                    self.history.addArrangedSubview(card)
                }
                self.history.addArrangedSubview(Print.control("Refresh") { [weak self] in self?.reload() })
            } catch {
                guard let self, self.cloud.user == owner, !Task.isCancelled else { return }
                self.history.arrangedSubviews.forEach { $0.removeFromSuperview() }
                let retry = Print.control("Try again") { [weak self] in self?.reload() }
                self.history.addArrangedSubview(self.emptyState("Can’t load reports", "Check your connection and try again.",
                                                               art: "Detective", layout: .section, action: retry))
            }
        }
    }
}

final class ErasurePage: WalkPage {
    private let heading = Print.display("Deleting account", size: 28)
    private let detail = Print.text("Checking your deletion request…", size: 17)
    private lazy var retry = Print.control("Retry deletion") { [weak self] in self?.resumeRemoval() }
    private lazy var done = Print.control("Back to sign in", ink: .ink, fill: .lemonade) { [weak self] in
        self?.closeStatus()
    }
    private var processing = false
    private var confirmed = false
    private var nextCheck: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        done.isHidden = !cloud.deletionSubmitted
        retry.isHidden = true
        body.addArrangedSubview(heading)
        body.addArrangedSubview(Print.inset([detail], on: .paper, pad: 16))
        body.addArrangedSubview(done)
        body.addArrangedSubview(retry)
        body.addArrangedSubview(Print.control("Copy support email") {
            UIPasteboard.general.string = SitePage.support
        })
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        resumeRemoval()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        nextCheck?.cancel()
    }

    func resumeRemoval() {
        guard !processing, !confirmed, cloud.deletingAccount, viewIfLoaded?.window != nil else { return }
        nextCheck?.cancel()
        processing = true
        retry.isHidden = true
        if !cloud.deletionSubmitted { detail.text = "Checking your deletion request…" }
        Task { [weak self] in
            guard let self else { return }
            defer { self.processing = false }
            do {
                let state = try await self.cloud.finishRemoval()
                guard self.cloud.deletionSubmitted, self.viewIfLoaded?.window != nil else { return }
                self.done.isHidden = false
                switch state {
                case .complete:
                    self.confirmed = true
                    self.heading.text = "Account deleted"
                    self.detail.text = "Your account and uploaded files have been deleted. Sisi keeps a deletion receipt for up to 30 days to confirm your request."
                    UIAccessibility.post(notification: .announcement, argument: self.heading.text)
                case .accepted:
                    self.heading.text = "Request received"
                    self.detail.text = "Your profile is no longer visible. Allow a few minutes to remove your files and sign-in details. Large uploads and retries can take longer. You can close Sisi and reopen it to check progress."
                    self.nextCheck = Task { [weak self] in
                        do { try await Task.sleep(for: .seconds(12)) } catch { return }
                        guard self?.view.window?.windowScene?.activationState == .foregroundActive else { return }
                        self?.resumeRemoval()
                    }
                case .unknown:
                    self.heading.text = "Status unavailable"
                    self.detail.text = "Your request was accepted. We can’t confirm completion. Receipts expire 30 days after deletion. Contact Sisi if you need help."
                }
            } catch {
                guard self.cloud.deletingAccount else { return }
                self.retry.isHidden = false
                if self.cloud.deletionSubmitted {
                    self.done.isHidden = false
                    self.heading.text = "Request received"
                    self.retry.setTitle("Check status", for: .normal)
                    self.detail.text = "Cleanup continues on the server. Reconnect and check again for confirmation."
                } else {
                    self.detail.text = "We couldn’t confirm every step. Unlock your phone, check your connection and retry. Your original request will resume."
                }
            }
        }
    }

    private func closeStatus() {
        guard cloud.deletionSubmitted else { return }
        if confirmed {
            returnToLogin()
        } else {
            notice("Leave this status page?", "Deletion will continue. Going back to sign in removes this phone’s status receipt, so you won’t see the final confirmation here.",
                   confirm: "Back to sign in", dismissTitle: "Keep checking") { [weak self] in self?.returnToLogin() }
        }
    }

    private func returnToLogin() {
        do {
            try cloud.dismissDeletionStatus()
            nextCheck?.cancel()
            navigationController?.setViewControllers([AccountPage()], animated: false)
        } catch {
            notice("Unlock your phone", "Try again to clear this status receipt.")
        }
    }
}

extension WalkPage {
    func siteLink(_ title: String, _ document: SitePage.Document, ink: UIColor = .printInk) -> UIButton {
        Print.link(title, ink: ink) { [weak self] in
            guard let base = SitePage.base else {
                self?.notice(title, "This page is currently unavailable.")
                return
            }
            self?.push(SitePage(document.url(on: base)))
        }
    }
}

final class SitePage: WalkPage, WKNavigationDelegate {
    enum Document: String, CaseIterable {
        case home = "", terms = "terms/", privacy = "privacy/"

        var title: String {
            switch self {
            case .home: return "About Sisi"
            case .terms: return "Terms of use"
            case .privacy: return "Privacy Policy"
            }
        }

        func url(on base: URL) -> URL {
            self == .home ? base : base.appending(path: rawValue)
        }
    }

    static let support = "Sisihelpumore2026@gmail.com"
    static var base: URL? {
        guard let host = Bundle.main.infoDictionary?["PagesHost"] as? String, host.contains("."),
              let url = URL(string:"https://\(host)/"), url.host == host else { return nil }
        return url
    }

    private static func document(for url: URL?) -> Document? {
        guard let url, let origin = Self.base, url.scheme == "https", url.host == origin.host,
              url.user == nil, url.password == nil, url.port == nil || url.port == 443,
              url.query == nil else { return nil }
        switch url.path(percentEncoded: true) {
        case "", "/": return url.fragment == nil ? .home : nil
        case "/privacy", "/privacy/": return url.fragment == nil ? .privacy : nil
        case "/terms", "/terms/": return url.fragment == nil || url.fragment == "coins" ? .terms : nil
        default: return nil
        }
    }

    static func onlineRequest(for url: URL) -> URLRequest? {
        guard document(for: url) != nil else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("no-cache, no-store", forHTTPHeaderField: "Cache-Control")
        return request
    }

    private var address: URL
    private var web: WKWebView?
    private enum Phase { case idle, requesting, rendering, reading }
    private var phase = Phase.idle
    private let heading = Print.display("", size: 27)
    private let reader = Print.column([], gap: 0)
    private let state = Print.text("", size: 15)
    private var pageLoader: UIView?
    init(_ address: URL) {
        self.address = address
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { return nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        backRow(heading)
        body.addArrangedSubview(state)
        body.addArrangedSubview(reader)
        let readingHeight = reader.heightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.heightAnchor, multiplier: 0.72)
        readingHeight.priority = UILayoutPriority(999)
        readingHeight.isActive = true
        body.addArrangedSubview(Print.control("Reload") { [weak self] in self?.refresh() })
        refresh()
    }

    private func discardDocument() {
        phase = .idle
        pageLoader?.removeFromSuperview()
        pageLoader = nil
        web?.navigationDelegate = nil
        web?.stopLoading()
        web?.removeFromSuperview()
        web = nil
        reader.isHidden = true
    }

    private func refresh() {
        discardDocument()
        guard let request = Self.onlineRequest(for: address) else { unavailable(); return }
        title = Self.document(for: address)?.title
        heading.text = title
        state.isHidden = true
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let next = WKWebView(frame: .zero, configuration: configuration)
        next.allowsLinkPreview = false
        next.allowsBackForwardNavigationGestures = false
        next.navigationDelegate = self
        web = next
        reader.addArrangedSubview(next)
        reader.isHidden = false
        next.alpha = 0
        let loader = Print.column([SisiPrint(side: 56, tilt: -0.065), Print.loading("Loading page")], gap: 18)
        loader.alignment = .center
        loader.isUserInteractionEnabled = false
        loader.translatesAutoresizingMaskIntoConstraints = false
        reader.addSubview(loader)
        NSLayoutConstraint.activate([
            loader.centerXAnchor.constraint(equalTo: reader.centerXAnchor),
            loader.centerYAnchor.constraint(equalTo: reader.centerYAnchor),
            loader.widthAnchor.constraint(lessThanOrEqualTo: reader.widthAnchor)
        ])
        pageLoader = loader
        phase = .requesting
        if next.load(request) == nil { unavailable() }
    }
    private func unavailable() {
        discardDocument()
        state.text = "Page unavailable. Check your connection and tap Reload. For help, email \(Self.support)."
        state.isHidden = false
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === web else { return }
        unavailable()
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === web, phase == .rendering else { return }
        phase = .reading
        pageLoader?.removeFromSuperview()
        pageLoader = nil
        webView.alpha = 1
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard webView === web, response.isForMainFrame else { decisionHandler(.cancel); return }
        guard phase == .requesting, let http = response.response as? HTTPURLResponse, http.statusCode == 200,
              http.mimeType == "text/html", let destination = Self.document(for: http.url),
              destination == Self.document(for: address) else {
            decisionHandler(.cancel)
            unavailable()
            return
        }
        phase = .rendering
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard webView === web else { decisionHandler(.cancel); return }
        let url = navigationAction.request.url
        if let url, navigationAction.navigationType == .linkActivated, navigationAction.sourceFrame.isMainFrame,
           url.absoluteString == "https://reportaproblem.apple.com/" {
            decisionHandler(.cancel)
            UIApplication.shared.open(url, options: [:]) { [weak self] opened in
                if !opened { self?.notice("Apple refunds", "Visit reportaproblem.apple.com in your browser.") }
            }
            return
        }
        if let url, navigationAction.navigationType == .linkActivated,
           navigationAction.sourceFrame.isMainFrame,
           url.absoluteString == "mailto:" + Self.support {
            decisionHandler(.cancel)
            UIApplication.shared.open(url, options: [:]) { [weak self] opened in
                guard !opened else { return }
                self?.notice("Email Sisi", Self.support, confirm: "Copy email") {
                    UIPasteboard.general.string = Self.support
                }
            }
            return
        }
        guard navigationAction.targetFrame?.isMainFrame == true, let url,
              let destination = Self.document(for: url), navigationAction.request.httpMethod == "GET" else {
            decisionHandler(.cancel)
            if navigationAction.targetFrame?.isMainFrame == true { unavailable() }
            return
        }
        switch navigationAction.navigationType {
        case .linkActivated, .reload, .backForward:
            decisionHandler(.cancel)
            address = url
            refresh()
        case .other where phase == .requesting && destination == Self.document(for: address):
            decisionHandler(.allow)
        default:
            decisionHandler(.cancel)
            unavailable()
        }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if webView === web, phase != .reading { unavailable() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if webView === web, phase != .reading { unavailable() }
    }
}
