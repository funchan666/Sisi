import UIKit

@MainActor
class WalkPage: UIViewController {
    let scroll = UIScrollView()
    let body = Print.column([], gap: 16)
    let book = ColorBook.shared
    let cloud = Cloud.shared
    var dark = false
    var stock: UIColor { .sheet }
    private var start: NSLayoutConstraint!
    private var end: NSLayoutConstraint!
    private var top: NSLayoutConstraint!
    private var bottom: NSLayoutConstraint!
    private var centered: NSLayoutConstraint!
    private var rows = [UIStackView]()
    private var working = false

    var ink: UIColor { dark ? .paper : .printInk }
    override var preferredStatusBarStyle: UIStatusBarStyle { dark ? .lightContent : .default }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = dark ? .ink : stock
        view.addSubview(scroll)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.keyboardDismissMode = .interactive
        scroll.alwaysBounceVertical = true
        scroll.addSubview(body)
        body.translatesAutoresizingMaskIntoConstraints = false
        let safe = view.safeAreaLayoutGuide
        let content = scroll.contentLayoutGuide
        let frame = scroll.frameLayoutGuide
        start = body.leftAnchor.constraint(greaterThanOrEqualTo: safe.leftAnchor, constant: 18)
        end = body.rightAnchor.constraint(lessThanOrEqualTo: safe.rightAnchor, constant: -18)
        centered = body.centerXAnchor.constraint(equalTo: safe.centerXAnchor)
        top = body.topAnchor.constraint(equalTo: content.topAnchor)
        bottom = body.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        let wide = body.widthAnchor.constraint(equalTo: frame.widthAnchor)
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.widthAnchor.constraint(equalTo: frame.widthAnchor),
            start, end, centered, top, bottom, wide,
            body.widthAnchor.constraint(lessThanOrEqualToConstant: 640)
        ])
        let dismiss = UITapGestureRecognizer(target: self, action: #selector(endTyping))
        dismiss.cancelsTouchesInView = false
        dismiss.delegate = self
        scroll.addGestureRecognizer(dismiss)
        NotificationCenter.default.addObserver(self, selector: #selector(revealField),
                                                name: UIResponder.keyboardDidShowNotification, object: nil)
    }

    @objc private func endTyping() { view.endEditing(true) }
    @objc private func revealField() {
        func active(in parent: UIView) -> UIView? {
            if parent.isFirstResponder { return parent }
            for child in parent.subviews {
                if let field = active(in: child) { return field }
            }
            return nil
        }
        guard let f = active(in: body) else { return }
        scroll.scrollRectToVisible(f.convert(f.bounds.insetBy(dx: 0, dy: -16), to: scroll), animated: true)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaLayoutGuide.layoutFrame
        var bounds = safe
        var y = safe.minY
        var foot: CGFloat = 24
        #if SISI_RESERVED_REGIONS
        if #available(iOS 27.1, *) {
            for cut in view.reservedRegions(kind: .division) where cut.isActive && cut.frame.intersects(bounds) {
                let f = cut.frame
                if f.height > f.width {
                    let left = f.minX - safe.minX
                    let right = safe.maxX - f.maxX
                    if max(left,right) > 260 {
                        bounds.size.width = max(left,right)
                        if right > left { bounds.origin.x = f.maxX }
                    }
                } else {
                    // Keep a continuous scroll axis with room to scroll controls clear of the fold.
                    foot = max(foot, f.height + 48)
                }
            }
            for region in view.reservedRegions(kind: .occlusion) where region.isActive {
                let header = CGRect(x: bounds.minX, y: y, width: bounds.width, height: 52)
                if region.frame.intersects(header) { y = max(y, region.frame.maxY) }
            }
        }
        #endif
        let padding = min(20, max(8, bounds.width * 0.05))
        start.constant = bounds.minX - safe.minX + padding
        end.constant = bounds.maxX - safe.maxX - padding
        centered.constant = bounds.midX - safe.midX
        top.constant = y + 8
        bottom.constant = -foot
        let stack = bounds.width < 335 || traitCollection.preferredContentSizeCategory >= .extraExtraExtraLarge
        for row in rows where row.axis != (stack ? .vertical : .horizontal) {
            row.axis = stack ? .vertical : .horizontal
        }
    }

    func adaptive(_ items: [UIView]) -> UIStackView {
        let r = Print.row(items)
        rows.append(r)
        return r
    }

    func clear() {
        rows.removeAll()
        body.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }

    func header(_ title: String) {
        let back = Print.link("", ink: ink, icon: "Return") { [weak self] in self?.pop() }
        back.accessibilityLabel = "Back"
        back.widthAnchor.constraint(equalToConstant: 46).isActive = true
        let heading = Print.display(title, size: 27, color: ink)
        heading.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = Print.row([back, heading], gap: 13, equal: false)
        row.alignment = .center
        body.addArrangedSubview(row)
    }

    func push(_ vc: UIViewController) {
        guard navigationController?.topViewController === self, navigationController?.transitionCoordinator == nil else { return }
        navigationController?.pushViewController(vc, animated: true)
    }
    func pop() { navigationController?.popViewController(animated: true) }

    func notice(_ title: String, _ detail: String, confirm: String? = nil, action: (() -> Void)? = nil) {
        guard presentedViewController == nil, viewIfLoaded?.window != nil else { return }
        let page = WalkPage()
        page.loadViewIfNeeded()
        page.body.addArrangedSubview(Print.text(title, size: 28, weight: .black))
        page.body.addArrangedSubview(Print.text(detail))
        if let confirm {
            page.body.addArrangedSubview(Print.button(confirm, orange: true) { [weak page] in
                page?.dismiss(animated: true, completion: action)
            })
        }
        page.body.addArrangedSubview(Print.link(confirm == nil ? "Close" : "Cancel") { [weak page] in
            page?.dismiss(animated: true)
        })
        page.sheetPresentationController?.detents = [.medium(), .large()]
        present(page, animated: true)
    }

    func performWork(_ block: @escaping @MainActor () async throws -> Void) {
        guard !working else { return }
        working = true
        let status = Print.text("Working…", weight: .bold, color: ink)
        body.addArrangedSubview(status)
        UIAccessibility.post(notification: .announcement, argument: status.text)
        Task { [weak self] in
            defer { self?.working = false; status.removeFromSuperview() }
            do { try await block() }
            catch is CancellationError { }
            catch {
                guard let self, self.navigationController == nil || self.navigationController?.topViewController === self else { return }
                self.notice("Couldn’t finish", error.localizedDescription)
            }
        }
    }
}

extension WalkPage: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v = touch.view
        while let node = v {
            if node is UIControl { return false }
            v = node.superview
        }
        return true
    }
}
