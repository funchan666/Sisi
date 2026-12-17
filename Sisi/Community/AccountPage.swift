import UIKit
import WebKit

final class AccountPage: WalkPage {
    var inboxAfterSignIn = false
    var invitationAfterSignIn: SocialInvite?

    // The last strip of the street print is unprinted cream paper.
    private static let paper = Shade(rgb: 0xFDF2DF).color
    private static let navy = Shade(rgb: 0x102A47).color
    private static let buttonTitle = "Sign in with one tap"
    override var stock: UIColor { cloud.user == nil ? Self.paper : .peachPaper }
    override var fullBleed: Bool { submitControl != nil || cloud.user == nil }
    override var preferredStatusBarStyle: UIStatusBarStyle {
        cloud.user == nil ? .darkContent : super.preferredStatusBarStyle
    }

    private var agreed = false
    private var submitting = false
    private let check = Print.text("", size: 15, weight: .bold, color: AccountPage.paper)
    private let feedback = Print.text("", size: 15, weight: .medium, color: Shade(rgb: 0x9C2E12).color)
    private let actionTitle = Print.text(AccountPage.buttonTitle, size: 19, weight: .bold, color: .white)
    private var portraitConstraints: [NSLayoutConstraint] = []
    private var landscapeConstraints: [NSLayoutConstraint] = []
    private var consentControl: UIButton?
    private var submitControl: UIButton?
    private var agreementLayout: ((CGFloat) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        if let id = cloud.user { showAccount(id) }
        else { showSignIn() }
    }

    private func showSignIn() {
        scroll.alwaysBounceVertical = false
        scroll.showsVerticalScrollIndicator = false
        body.spacing = 0

        let brand = Print.display("Sisi", size: 60, color: Self.navy)
        brand.textAlignment = .center
        let line = Print.text("Spot a color. Find a friend.", size: 18, weight: .semibold,
                              color: Self.navy.withAlphaComponent(0.86))
        line.textAlignment = .center
        let identity = Print.column([brand, line], gap: 1)

        actionTitle.textAlignment = .center
        let face = Print.inset([actionTitle], on: Self.navy, pad: 16)
        let button = PrintAction(face, label: Self.buttonTitle) { [weak self] in self?.signIn() }
        face.layer.cornerRadius = 29
        face.layer.cornerCurve = .continuous
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 58).isActive = true
        submitControl = button
        feedback.textAlignment = .center
        feedback.isHidden = true
        let consent = agreement()
        let actions = Print.column([button, consent, feedback], gap: 8)
        actions.setCustomSpacing(2, after: consent)

        let top = UIView()
        let middle = UIView()
        let bottom = UIView()
        // Limit the measure of the sign-in area independently of the street
        // illustration, which can fill a wider safe column.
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
        fill.priority = UILayoutPriority(600)
        NSLayoutConstraint.activate([
            fill,
            top.heightAnchor.constraint(greaterThanOrEqualToConstant: 2),
            middle.heightAnchor.constraint(equalTo: top.heightAnchor, multiplier: 1.55, constant: 16),
            bottom.heightAnchor.constraint(equalTo: top.heightAnchor, multiplier: 0.45)
        ])
        placeStreet(in: street)
        if !cloud.configured || SitePage.base == nil {
            button.isEnabled = false
            button.alpha = 0.5
            showFeedback("Sign-in is unavailable right now.")
        }
    }

    private func placeStreet(in space: UIView) {
        // The picture bleeds into the safe area. All text stays in WalkPage's
        // safe column. On shorter screens crop only the open sky above the bird.
        let scene = UIImageView(image: UIImage(named: "WelcomeStreet"))
        scene.translatesAutoresizingMaskIntoConstraints = false
        scene.contentMode = .scaleAspectFill
        scene.clipsToBounds = true
        scene.isAccessibilityElement = false
        scene.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        scene.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        scroll.insertSubview(scene, at: 0)
        let content = scroll.contentLayoutGuide
        let fullWidth = scene.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        fullWidth.priority = UILayoutPriority(760)
        let sky = scene.topAnchor.constraint(equalTo: content.topAnchor)
        sky.priority = UILayoutPriority(500)
        let focalArea = space.heightAnchor.constraint(greaterThanOrEqualTo: scene.widthAnchor, constant: -12)
        focalArea.priority = UILayoutPriority(800)
        portraitConstraints = [
            fullWidth, sky, focalArea,
            scene.widthAnchor.constraint(lessThanOrEqualTo: body.widthAnchor, multiplier: 1.2),
            scene.centerXAnchor.constraint(equalTo: body.centerXAnchor),
            scene.topAnchor.constraint(lessThanOrEqualTo: content.topAnchor),
            scene.bottomAnchor.constraint(equalTo: space.bottomAnchor),
            scene.heightAnchor.constraint(equalTo: scene.widthAnchor, multiplier: 1402.0 / 1122.0)
        ]
        landscapeConstraints = [
            space.widthAnchor.constraint(equalTo: body.widthAnchor, multiplier: 0.42),
            scene.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scene.trailingAnchor.constraint(equalTo: space.trailingAnchor),
            scene.topAnchor.constraint(equalTo: content.topAnchor),
            scene.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ]
        NSLayoutConstraint.activate(portraitConstraints)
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
            self.feedback.isHidden = true
            self.refreshAgreement()
        }
        consentControl = toggle
        refreshAgreement()
        let terms = siteLink("Terms", "terms/", ink: Self.navy)
        let privacy = siteLink("Privacy Policy", "privacy/", ink: Self.navy)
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

        // PrintAction has no UIButton title. Give it the width of its custom
        // caption so its 44 pt hit target never becomes the text layout width.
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
        guard let button = submitControl, body.bounds.width > 0 else { return }
        let sideBySide = body.bounds.width >= 500 && body.bounds.width > view.safeAreaLayoutGuide.layoutFrame.height
        if (body.axis == .horizontal) != sideBySide {
            NSLayoutConstraint.deactivate(sideBySide ? portraitConstraints : landscapeConstraints)
            body.axis = sideBySide ? .horizontal : .vertical
            body.spacing = sideBySide ? 24 : 0
            NSLayoutConstraint.activate(sideBySide ? landscapeConstraints : portraitConstraints)
        }
        if button.bounds.width > 0 { agreementLayout?(button.bounds.width) }
    }

    private func showFeedback(_ message: String) {
        feedback.text = message
        feedback.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: message)
        if view.window != nil {
            view.layoutIfNeeded()
            scroll.scrollRectToVisible(feedback.convert(feedback.bounds, to: scroll),
                                       animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    // Keep an account transition on the initiating screen until the Keychain
    // and the active book agree on the new owner.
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
        guard !submitting, cloud.user == nil, cloud.configured, SitePage.base != nil,
              navigationController?.topViewController === self,
              navigationController?.transitionCoordinator == nil else { return }
        guard agreed else {
            showFeedback("Check the box to agree before signing in.")
            return
        }
        submitting = true
        feedback.isHidden = true
        actionTitle.text = "Signing in…"
        submitControl?.accessibilityLabel = actionTitle.text
        UIAccessibility.post(notification: .announcement, argument: actionTitle.text)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.changeSession { try await self.cloud.signInAnonymously() }
            } catch {
                self.submitting = false
                self.actionTitle.text = Self.buttonTitle
                self.submitControl?.accessibilityLabel = self.actionTitle.text
                self.showFeedback(error.localizedDescription)
            }
        }
    }

    private let profileSlot = Print.column([], gap: 0)
    private let albumSlot = Print.column([], gap: 0)
    private var profileRequest: Task<Void, Never>?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard let id = cloud.user, profileSlot.superview != nil else { return }
        updateBookCover()
        profileRequest?.cancel()
        profileRequest = Task { [weak self] in
            guard let self else { return }
            do {
                let person: Photographer = try await cloud.rpc("person", ["id": id.uuidString])
                guard !Task.isCancelled, cloud.user == id else { return }
                let intro = identity(person, note: "View profile · " + id.friendCode, size: 72)
                let face = Print.inset([intro], on: .paper, pad: 10)
                let button = PrintAction(face, label: person.name, detail: "My profile") { [weak self] in
                    self?.push(ProfilePage(id))
                }
                profileSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
                profileSlot.addArrangedSubview(button)
            } catch {
                // The profile link and book remain available when the network is down.
            }
        }
    }

    private func updateBookCover() {
        albumSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let total = book.walks.reduce(0) { $0 + $1.finds.count }
        let caption = book.failed ? "Reopen your collection" : total == 0 ? "Start your collection" :
            total == 1 ? "1 photo" : "\(total.formatted()) photos"
        let title = Print.display("My book", size: 26, color: .ink, design: .serif)
        let detail = Print.text(caption, size: 15, weight: .medium, color: .ink)
        let label = Print.column([title, detail], gap: 4)
        let cover = Print.sideBySide(label, art: "PocketBook", width: 62)
        let face = Print.inset([cover], on: .lilac, pad: 14, gap: 10)
        let latest = Array(book.walks.lazy.flatMap { $0.finds.reversed() }.prefix(3))
        let shots = latest.compactMap { find -> UIView? in
            guard let image = book.preview(find, pixels: 360) else { return nil }
            let shot = Print.art(image, ratio: 0.78)
            shot.layer.cornerRadius = 8
            return shot
        }
        if shots.count == 3 { face.addArrangedSubview(Print.row(shots, gap: 5)) }
        albumSlot.addArrangedSubview(PrintAction(face, label: "My book", detail: caption) { [weak self] in
            self?.push(BookPage())
        })
    }

    private func showAccount(_ id: UUID) {
        header(homeSection == nil ? "Account" : "Me")
        let intro = Print.sideBySide(Print.display("My profile", size: 23, color: .ink),
                                     art: "Walker", width: 72, leading: true)
        profileSlot.addArrangedSubview(PrintAction(Print.inset([intro], on: .paper, pad: 10),
                                                  label: "My profile") { [weak self] in
            self?.push(ProfilePage(id))
        })
        let connections = adaptive([
            Print.link("Friends", ink: .ink) { [weak self] in self?.push(PeoplePage(.friends)) },
            Print.link("Following", ink: .ink) { [weak self] in self?.push(PeoplePage(.following)) },
            Print.link("Followers", ink: .ink) { [weak self] in self?.push(PeoplePage(.followers)) }
        ], minimum: 88)
        connections.spacing = 3
        let profile = Print.inset([profileSlot, connections], on: .paper, pad: 6, gap: 1)
        profile.layer.cornerCurve = .continuous
        profile.layer.cornerRadius = 20
        body.addArrangedSubview(profile)
        body.addArrangedSubview(albumSlot)
        body.addArrangedSubview(Print.quickLink("Liked walks", art: "Prints", on: .pool) { [weak self] in
            let page = WallPage()
            page.likedOnly = true
            self?.push(page)
        })
        body.addArrangedSubview(openWalletButton())
        body.addArrangedSubview(Print.display("Privacy & safety", size: 23))
        let safety = Print.inset([
            Print.link("Blocked people", ink: .ink) { [weak self] in self?.push(BlockedPage()) },
            Print.link("Community guidelines", ink: .ink) { [weak self] in
                self?.notice("Street etiquette", "Avoid identifiable bystanders, private addresses and license plates. No harassment, spam or stolen work. Tap More on a walk to report a post or block its author.")
            },
            siteLink("Privacy policy", "privacy/", ink: .ink),
            siteLink("Terms of use", "terms/", ink: .ink),
            siteLink("About Sisi", "", ink: .ink),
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
        if cloud.isDeviceAccount {
            body.addArrangedSubview(Print.text("Signing out ends access permanently. To remove your posts and account data, delete your account before signing out.", size: 15))
        }
        body.addArrangedSubview(adaptive([
            Print.link("Sign out") { [weak self] in self?.exitAccount(false) },
            Print.link("Delete account", ink: .stock(0xA03028, 0xFFB5AD)) { [weak self] in self?.exitAccount(true) }
        ], minimum: 135))
    }

    private func siteLink(_ title: String, _ path: String, ink: UIColor = .printInk) -> UIButton {
        Print.link(title, ink: ink) { [weak self] in
            guard let base = SitePage.base else {
                self?.notice(title, "This page is currently unavailable.")
                return
            }
            self?.push(SitePage(title, base.appending(path: path)))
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
        guard !CityWallet.shared.settling else {
            notice("Finishing up", "Wait for your coin request to finish before leaving this account.")
            return
        }
        let explanation: String
        if delete {
            explanation = "This permanently removes your profile, saved rooms, posts and conversations, plus this account’s book, palettes and scores on this device."
        } else if cloud.isDeviceAccount {
            explanation = "You’ll permanently lose access to this account, including its book and messages. Your posts will stay online. To remove your data, cancel and choose Delete account."
        } else {
            explanation = "This version can’t sign back in to your previous account. A new sign-in creates a separate account. Signing out leaves your posts online."
        }
        let wallet = CityWallet.shared
        let shownBalance = wallet.balance
        let balance = shownBalance.map { " Your last known balance is \($0.formatted()) coins." } ?? ""
        let pending = wallet.needsDelivery || wallet.hasApprovalRequest
        let warning = balance + (pending
            ? " A purchase may still be waiting for approval or delivery. Check purchases in City Coins first. You’ll lose access to this account’s coins and unlocks."
            : " You’ll lose access to this account’s coins, unlocks and any purchases still awaiting delivery.")
        notice(delete ? "Delete your account?" : "Sign out?", explanation + warning,
               confirm: delete ? "Delete permanently" : "Sign out") { [weak self] in
            self?.performWork(delete ? "Deleting account…" : "Signing out…") { [weak self] in
                guard let self, self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
                guard !wallet.settling else { throw ServiceError("Please wait for your coin request to finish.") }
                guard wallet.balance == shownBalance, (wallet.needsDelivery || wallet.hasApprovalRequest) == pending else {
                    self.notice("Your wallet changed", "Review the latest balance and purchase status in City Coins before leaving this account.",
                                confirm: "Open City Coins") { [weak self] in self?.push(CoinPage()) }
                    return
                }
                try await self.changeSession { try await self.cloud.leave(deleting: delete) }
            }
        }
    }
}

final class SitePage: WalkPage, WKNavigationDelegate {
    static let support = "Sisihelpumore2026@gmail.com"
    static var base: URL? {
        guard let host = Bundle.main.infoDictionary?["PagesHost"] as? String, host.contains("."),
              let url = URL(string:"https://\(host)/"), url.host == host else { return nil }
        return url
    }
    private let label: String
    private let address: URL
    private let web = WKWebView()
    private let state = Print.text("Loading…", size: 15)
    init(_ label: String, _ address: URL) {
        self.label = label
        self.address = address
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { return nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        header(label)
        web.navigationDelegate = self
        body.addArrangedSubview(state)
        body.addArrangedSubview(web)
        web.heightAnchor.constraint(equalTo:scroll.frameLayoutGuide.heightAnchor, multiplier:0.72).isActive = true
        body.addArrangedSubview(Print.link("Reload") { [weak self] in self?.refresh() })
        refresh()
    }
    private func refresh() {
        state.text = "Loading…"
        state.isHidden = false
        web.load(URLRequest(url:address))
    }
    private func unavailable() {
        state.text = "Page unavailable. Check your connection and tap Reload."
        state.isHidden = false
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        state.isHidden = true
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard response.isForMainFrame else { decisionHandler(.cancel); return }
        guard let http = response.response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              http.url?.scheme == "https", http.url?.host == address.host else {
            unavailable()
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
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
        decisionHandler(url?.scheme == "https" && url?.host == address.host ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as? URLError)?.code != .cancelled { unavailable() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as? URLError)?.code != .cancelled { unavailable() }
    }
}
