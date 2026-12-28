import XCTest
@testable import Sisi

final class ContinuityTests: XCTestCase {
    @MainActor
    func testTwistInvitationsRoundTripWithoutSendingAnAnswer() {
        var unique = Set<String>()
        for room in LiveWalk.allCases {
            for scene in room.scenes {
                let card = SocialInvite.twist(scene)
                XCTAssertTrue(unique.insert(card.invitation).inserted)
                XCTAssertEqual(scene.options.count, 3)
                for option in scene.options {
                    XCTAssertFalse(card.invitation.contains(option.ending))
                }
                for note in ["", "Your turn!", "选一个  Sisi twist · …"] {
                    let parsed = SocialInvite.split(card.appending(to: note))
                    XCTAssertEqual(parsed.note, note)
                    XCTAssertEqual(parsed.attachment?.invitation, card.invitation)
                }
                XCTAssertNil(SocialInvite.read(card.invitation + " changed"))
                let inline = "Quoted " + card.invitation
                XCTAssertNil(SocialInvite.split(inline).attachment)
                XCTAssertEqual(SocialInvite.split(inline).note, inline)
            }
        }
        XCTAssertEqual(unique.count, 18)
    }

    @MainActor
    func testRoundUsesRoomTallyNotPersonalChoice() throws {
        let scene = LiveWalk.neon.scene(0)
        let data = Data(#"{"id":0,"open":false,"choice":1,"votes":[3,1,0]}"#.utf8)
        let result = try JSONDecoder().decode(PartyRound.self, from: data)
        XCTAssertEqual(result.total, 4)
        XCTAssertEqual(result.result(in: scene), scene.options[0].ending)
        let tie = PartyRound(id: 0, open: false, choice: nil, votes: [2, 0, 2]).result(in: scene)
        XCTAssertTrue(tie.contains(scene.options[0].ending))
        XCTAssertTrue(tie.contains(scene.options[2].ending))
        XCTAssertFalse(tie.contains(scene.options[1].ending))
        for votes in [[0, 0, 0], [], [1, 2]] {
            let text = PartyRound(id: 0, open: false, choice: nil, votes: votes).result(in: scene)
            XCTAssertTrue(text.contains("No votes"))
        }
    }

    func testRoomKeepsLastCopyOfEachEventInOrder() {
        let sender = UUID()
        let id = UUID()
        let old = WalkAudience.Event(id: id, author: sender, name: "Kai", kind: "message", body: "Hey", avatar: nil)
        let gift = WalkAudience.Event(id: UUID(), author: sender, name: "Kai", kind: "gift", body: "camera", avatar: nil)
        let latest = WalkAudience.Event(id: id, author: sender, name: "Kai", kind: "message", body: "Hi", avatar: nil)
        let state = WalkAudience(wallet: nil, now: 42, total: 1, host: nil, viewers: [],
                                 events: [old, gift, gift, latest], round: nil)
        XCTAssertEqual(state.uniqueEvents, [gift, latest])
    }

    func testRoomStagesDescribeVotingWithoutShowingPlaybackTime() {
        let open = PartyRound(id: 1, open: true, choice: nil, votes: [1, 2, 0])
        let locked = PartyRound(id: 1, open: true, choice: 1, votes: [1, 2, 0])
        let result = PartyRound(id: 1, open: false, choice: 1, votes: [1, 2, 0])
        XCTAssertEqual(open.stageLabel(remaining: 45), "PICK A TWIST")
        XCTAssertEqual(open.stageLabel(remaining: 5), "LAST CALL TO VOTE")
        XCTAssertEqual(locked.stageLabel(remaining: 2), "VOTE LOCKED")
        XCTAssertEqual(result.stageLabel(remaining: 15), "THE REVEAL")
        XCTAssertEqual(result.stageLabel(remaining: 0), "SYNCING…")
    }

    func testArrivalBannerNeedsTwoCompleteRostersAndNewIDs() {
        let first = WalkAudience.Viewer(id: UUID(), name: "A", avatar: nil)
        let renamed = WalkAudience.Viewer(id: first.id, name: "B", avatar: nil)
        let joined = WalkAudience.Viewer(id: UUID(), name: "C", avatar: nil)
        func snapshot(_ viewers: [WalkAudience.Viewer], total: Int) -> WalkAudience {
            WalkAudience(wallet: nil, now: 1, total: total, host: nil, viewers: viewers, events: [], round: nil)
        }
        let before = snapshot([first], total: 2)
        let after = snapshot([joined, renamed], total: 3)
        let truncated = snapshot([first], total: 25)
        XCTAssertEqual(after.arrivals(after: before), [joined])
        XCTAssertTrue(after.arrivals(after: truncated).isEmpty)
        XCTAssertTrue(truncated.arrivals(after: before).isEmpty)
        XCTAssertTrue(before.arrivals(after: after).isEmpty)
    }

    func testPartyWindowsAndInvalidBallots() {
        let voting = PartyRound(id: 1, open: true, choice: nil, votes: [0, 0, 0])
        XCTAssertEqual(voting.remaining(at: 60), 45)
        XCTAssertEqual(voting.remaining(at: 104.75), 0.25)
        XCTAssertNil(voting.remaining(at: 105))
        let result = PartyRound(id: 1, open: false, choice: 0, votes: [1, 0, 0])
        XCTAssertEqual(result.remaining(at: 105), 15)
        XCTAssertEqual(result.remaining(at: 119.75), 0.25)
        XCTAssertNil(result.remaining(at: 120))
        XCTAssertNil(result.remaining(at: 104))
        XCTAssertNil(result.remaining(at: .infinity))
        XCTAssertNil(PartyRound(id: Int.max, open: true, choice: nil, votes: [1, 0, 0]).remaining(at: 60))
        for choice in [-1, 1, 3] {
            XCTAssertNil(PartyRound(id: 1, open: true, choice: choice, votes: [1, 0, 0]).remaining(at: 60))
        }
        for votes in [[1, 1], [0, -1, 0], [Int.max, 0, 1]] {
            XCTAssertNil(PartyRound(id: 1, open: true, choice: nil, votes: votes).remaining(at: 60))
        }
    }

    func testLoginPrefersEmailAndRequiresRegistrationForOneTap() throws {
        func read(anonymous: Bool, email: Bool, closed: Bool = false, entry: String? = nil) throws -> LoginOptions {
            let data = Data("""
            {"external":{"anonymous_users":\(anonymous),"email":\(email)},"disable_signup":\(closed)}
            """.utf8)
            let decoder = JSONDecoder()
            decoder.userInfo[LoginOptions.preferenceKey] = entry
            return try decoder.decode(LoginOptions.self, from: data)
        }
        let preferred = try read(anonymous: true, email: true)
        XCTAssertEqual(preferred.mode, .email)
        XCTAssertTrue(preferred.canRegister)
        let returning = try read(anonymous: true, email: true, entry: "one_tap")
        XCTAssertEqual(returning.mode, .oneTap)
        XCTAssertTrue(returning.emailAvailable)
        XCTAssertFalse(returning.canRegister)
        XCTAssertEqual(try read(anonymous: true, email: true, entry: "unknown"), preferred)
        XCTAssertEqual(try read(anonymous: false, email: true, entry: "one_tap"), preferred)
        XCTAssertEqual(try read(anonymous: true, email: true, closed: true, entry: "one_tap").mode, .email)
        let oneTap = try read(anonymous: true, email: false)
        XCTAssertEqual(oneTap.mode, .oneTap)
        XCTAssertFalse(oneTap.canRegister)
        XCTAssertEqual(try read(anonymous: false, email: true), preferred)
        let existing = try read(anonymous: true, email: true, closed: true)
        XCTAssertEqual(existing.mode, .email)
        XCTAssertFalse(existing.canRegister)
        XCTAssertEqual(try read(anonymous: false, email: true, closed: true), existing)
        XCTAssertThrowsError(try read(anonymous: false, email: false))
        XCTAssertThrowsError(try read(anonymous: false, email: false, closed: true))
        XCTAssertThrowsError(try read(anonymous: true, email: false, closed: true))
        let incomplete = Data(#"{"external":{"email":true},"disable_signup":false}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(LoginOptions.self, from: incomplete))
    }

    func testEmailSessionChecksIdentityAndTokens() throws {
        let owner = UUID()
        let address = "Walker@example.com"
        func signIn(anonymous: Bool = false, email: String = "walker@example.com",
                    access: String = "a", refresh: String = "r") throws -> Session {
            let data = Data("""
            {"user":{"id":"\(owner)","email":"\(email)","is_anonymous":\(anonymous)},
             "access_token":"\(access)","refresh_token":"\(refresh)"}
            """.utf8)
            return try Session.emailSession(from: data, address: address, registering: false)
        }
        XCTAssertEqual(try signIn().user.id, owner)
        XCTAssertThrowsError(try signIn(anonymous: true))
        XCTAssertThrowsError(try signIn(email: "someone@example.com"))
        XCTAssertThrowsError(try signIn(access: ""))
        XCTAssertThrowsError(try signIn(refresh: ""))
        let pending = Data("""
        {"id":"\(owner)","email":"walker@example.com","is_anonymous":false}
        """.utf8)
        XCTAssertThrowsError(try Session.emailSession(from: pending, address: address, registering: true)) { error in
            guard case LoginIssue.confirmationRequired = error else { return XCTFail("Expected email confirmation") }
        }
    }

    func testOneTapRequiresAnAnonymousIdentityAndBothTokens() throws {
        let owner = UUID()
        let data = Data("""
        {"user":{"id":"\(owner)","is_anonymous":true},"access_token":"a","refresh_token":"r"}
        """.utf8)
        var session = try Session.newAnonymous(from:data)
        XCTAssertEqual(session.user.id, owner)
        session.erasure = UUID()
        let stored = try JSONEncoder().encode(session)
        XCTAssertThrowsError(try Session.newAnonymous(from:stored))
        XCTAssertEqual(try JSONDecoder().decode(Session.self, from:stored).erasure, session.erasure)
        for invalid in [("a","r",false),("","r",true),("a","",true)] {
            let input = Data("""
            {"user":{"id":"\(owner)","is_anonymous":\(invalid.2)},"access_token":"\(invalid.0)","refresh_token":"\(invalid.1)"}
            """.utf8)
            XCTAssertThrowsError(try Session.newAnonymous(from:input))
        }
    }

    func testDeletionReceiptCannotRestoreAnAccount() throws {
        let id = UUID()
        let data = try JSONEncoder().encode(DeletionTicket(deletionReceipt: id))
        let fields = try JSONDecoder().decode([String: UUID].self, from: data)
        XCTAssertEqual(fields, ["deletionReceipt": id])
        XCTAssertThrowsError(try JSONDecoder().decode(Session.self, from: data))
        XCTAssertThrowsError(try Session.newAnonymous(from: data))
    }

    func testDeletionRequiresExplicitCompletion() throws {
        let id = UUID()
        let decoder = JSONDecoder()
        let accepted = try decoder.decode(DeletionStatus.self, from: Data("""
        {"state":"accepted","receipt":"\(id)"}
        """.utf8))
        XCTAssertEqual(accepted.receipt, id)
        XCTAssertEqual(accepted.state, .accepted)
        let unknown = try decoder.decode(DeletionStatus.self, from: Data(#"{"state":"unknown"}"#.utf8))
        XCTAssertEqual(unknown.state, .unknown)
        let complete = try decoder.decode(DeletionStatus.self, from: Data(#"{"state":"complete"}"#.utf8))
        XCTAssertEqual(complete.state, .complete)
        XCTAssertThrowsError(try decoder.decode(DeletionStatus.self, from: Data(#"{"state":"other"}"#.utf8)))
    }

    func testCoinPackCatalog() {
        let catalog: [(String, Int, Int)] = [
            ("mvonpijjjpziojxy", 99, 500), ("lpyfmvvkzuewvemm", 199, 1050),
            ("rftnqkzpjwbsvxhe", 299, 1620), ("ygwpllefomaegeav", 499, 2800),
            ("fynulukwomjsaxbv", 999, 5900), ("jtrkeznbudjwexxt", 1999, 12400),
            ("ukdzgqhvxsrlcwna", 2999, 19200), ("cxclcyrmtkbeyamd", 4999, 33500),
            ("bfqcrxagwnzezmyy", 9999, 72000)
        ]
        XCTAssertEqual(CoinPack.all.count, catalog.count)
        XCTAssertEqual(Set(CoinPack.all.map(\.id)).count, catalog.count)
        for (pack, expected) in zip(CoinPack.all, catalog) {
            XCTAssertEqual(pack.id, expected.0)
            XCTAssertEqual(pack.cents, expected.1)
            XCTAssertEqual(pack.coins, expected.2)
        }
        XCTAssertEqual(Set(ColorEdition.allCases.map(\.rawValue)), ["neon","trail"])
        XCTAssertEqual(ColorEdition.neon.cost, 120)
        XCTAssertEqual(ColorEdition.trail.cost, 240)
    }

    func testCoinPricesRequireKnownStoreAndCurrency() {
        for pack in CoinPack.all {
            let price = Decimal(pack.cents) / 100
            XCTAssertTrue(pack.acceptsPrice(price, currency: "USD", country: "USA"))
            XCTAssertFalse(pack.acceptsPrice(price + 1, currency: "USD", country: "USA"))
            XCTAssertFalse(pack.acceptsPrice(price, currency: "CAD", country: "USA"))
            XCTAssertFalse(pack.acceptsPrice(price, currency: "USD", country: ""))
            XCTAssertFalse(pack.acceptsPrice(price, currency: "", country: "CAN"))
            XCTAssertFalse(pack.acceptsPrice(0, currency: "CAD", country: "CAN"))
            XCTAssertTrue(pack.acceptsPrice(price + 1, currency: "CAD", country: "CAN"))
        }
    }

    @MainActor
    func testSiteNavigationOnlyRequestsPublishedDocumentsOnline() async throws {
        let base = try XCTUnwrap(SitePage.base)
        let host = try XCTUnwrap(base.host)
        let coins = try XCTUnwrap(URL(string: "https://\(host)/terms/#coins"))
        let documents = SitePage.Document.allCases.map { $0.url(on: base) }
        XCTAssertEqual(Set(documents), [base, base.appending(path: "terms/"), base.appending(path: "privacy/")])
        for url in documents + [coins] {
            let request = try XCTUnwrap(SitePage.onlineRequest(for: url))
            XCTAssertEqual(request.url, url)
            XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Cache-Control"), "no-cache, no-store")
        }
        for invalid in ["file:///terms/index.html", "data:text/html,offline", "about:blank",
                        "http://\(host)/", "https://\(host).example.org/", "https://\(host):8443/",
                        "https://example.org@\(host)/", "https://\(host)/terms/?next=elsewhere",
                        "https://\(host)/unknown/", "https://\(host)/#access_token=example",
                        "https://reportaproblem.apple.com/", "mailto:\(SitePage.support)"] {
            let url = try XCTUnwrap(URL(string: invalid))
            XCTAssertNil(SitePage.onlineRequest(for: url))
        }
    }

    func testPurchaseRetryAndRefundAreIndependentAndIdempotent() throws {
        let owner = UUID()
        XCTAssertNotEqual(PurchaseJournal.location(owner), PurchaseJournal.location(UUID()))
        var journal = PurchaseJournal()
        journal.approvals.insert(CoinPack.all[0].id)
        journal.pending = ["1:unverified","1:sale","1:refund","12:sale"]
        journal.signed = ["1:sale":"sale", "1:refund":"refund"]
        let data = try JSONEncoder().encode(journal)
        var restored = try JSONDecoder().decode(PurchaseJournal.self, from:data)
        restored.complete("1:sale")
        restored.complete("1:sale")
        XCTAssertEqual(restored.pending, ["1:refund","12:sale"])
        XCTAssertEqual(restored.signed, ["1:refund":"refund"])
        restored.complete("1:refund")
        XCTAssertEqual(restored.pending, ["12:sale"])
        XCTAssertTrue(restored.signed.isEmpty)
        XCTAssertEqual(restored.approvals, journal.approvals)
    }

    func testPendingPurchasesBlockOnlyTheirPackAndKeepSignedProof() throws {
        let first = CoinPack.all[0].id, second = CoinPack.all[1].id
        var journal = PurchaseJournal()
        journal.approvals.insert(second)
        journal.record(key: "1:sale", product: first, proof: "signed")
        journal.record(key: "2:unverified", product: second)
        let data = try JSONEncoder().encode(journal)
        var restored = try JSONDecoder().decode(PurchaseJournal.self, from: data)
        XCTAssertTrue(restored.blocks(first))
        XCTAssertFalse(restored.blocks(second))
        XCTAssertTrue(restored.awaitingProof)
        restored.dismissDeclined(second)
        XCTAssertFalse(restored.awaitingProof)
        XCTAssertTrue(restored.blocks(first))
        XCTAssertEqual(restored.signed["1:sale"], "signed")
        restored.complete("1:sale")
        XCTAssertFalse(restored.blocks(nil))
        let old = Data(#"{"approvals":[],"pending":["3:sale"],"signed":{"3:sale":"proof"}}"#.utf8)
        XCTAssertTrue(try JSONDecoder().decode(PurchaseJournal.self, from: old).blocks(first))
    }

    func testReportHistoryIncludesOpenAndClosedItems() throws {
        let data = Data("""
        [{"kind":"guide","reason":"Spam","created":"2026-10-01T12:00:00Z","resolved":null},
         {"kind":"room message","reason":"Spam","created":"2026-10-01T10:00:00Z","resolved":"2026-10-01T11:00:00Z"}]
        """.utf8)
        let rows = try JSONDecoder().decode([Cloud.ReportUpdate].self, from: data)
        XCTAssertEqual(rows.count, 2)
        XCTAssertNil(rows.first?.resolved)
        XCTAssertNotNil(rows.last?.resolved)
    }

    func testThreadPageDropsHiddenIDsAndAppliesOnlyServerReadReceipts() {
        let author = UUID()
        func message(_ text: String) -> WallLine {
            WallLine(id:UUID(), author:author, name:"A", body:text, created:nil, seen:false)
        }
        let old = message("previous"), removed = message("removed"), new = message("new")
        let page = ThreadUpdate(can_send:true, has_more:true, order:[new.id,old.id], read:[old.id], lines:[new])
        let result = page.merged(with:[removed,old])
        XCTAssertEqual(result.map(\.id), [new.id,old.id])
        XCTAssertEqual(result.map { $0.seen == true }, [false,true])
    }

    func testThreadIgnoresDuplicateIDsAndMissingRows() {
        let id = UUID()
        let first = WallLine(id: id, author: UUID(), name: "Kai", body: "yes", created: nil)
        let reply = ThreadUpdate(can_send: true, has_more: false, order: [id, UUID(), id], read: [id], lines: [first, first])
        let merged = reply.merged(with: [first, first])
        XCTAssertEqual(merged.map(\.id), [id])
        XCTAssertEqual(merged.first?.seen, true)
    }

    func testFoldAndOffscreenMessagesStayUnread() {
        let frame = CGRect(x:0,y:70,width:320,height:300)
        let bubble = CGRect(x:30,y:82,width:240,height:100)
        XCTAssertTrue(LetterVisibility.readable(row:bubble, viewport:frame, covered:[]))
        XCTAssertFalse(LetterVisibility.readable(row:bubble.offsetBy(dx:0,dy:270), viewport:frame, covered:[]))
        XCTAssertFalse(LetterVisibility.readable(row:bubble, viewport:frame,
                                                  covered:[CGRect(x:0,y:100,width:320,height:25)]))
        XCTAssertFalse(LetterVisibility.readable(row:bubble, viewport:.zero, covered:[]))
    }

    func testSubmissionAndMediaBoundaries() {
        XCTAssertTrue(MediaLimits.validSubmission(count:3, publicCity:"", caption:String(repeating:"a",count:350)))
        XCTAssertFalse(MediaLimits.validSubmission(count:2, publicCity:"", caption:""))
        XCTAssertFalse(MediaLimits.validSubmission(count:3, publicCity:String(repeating:"a",count:49), caption:""))
        XCTAssertFalse(MediaLimits.validSubmission(count:3, publicCity:"", caption:String(repeating:"a",count:351)))
        XCTAssertTrue(MediaLimits.acceptsUpload(8_000_000, video:false))
        XCTAssertFalse(MediaLimits.acceptsUpload(8_000_001, video:false))
        XCTAssertTrue(MediaLimits.acceptsUpload(25_000_000, video:true))
        XCTAssertFalse(MediaLimits.acceptsUpload(25_000_001, video:true))
        XCTAssertFalse(MediaLimits.acceptsUpload(0, video:true))
        XCTAssertFalse(MediaLimits.acceptsDimensions(Int.max,Int.max))
        XCTAssertTrue(MediaLimits.acceptsDimensions(8064,6048))
    }

    func testOfflineRetentionDoesNotIncludePermissionErrors() {
        XCTAssertTrue(NetworkPolicy.transient(URLError(.timedOut)))
        XCTAssertTrue(NetworkPolicy.transient(TemporaryFailure()))
        XCTAssertFalse(NetworkPolicy.transient(ServiceError("Access revoked")))
        XCTAssertFalse(NetworkPolicy.transient(URLError(.userAuthenticationRequired)))
        XCTAssertEqual(NetworkPolicy.delay(base:6, failures:0),6)
        XCTAssertEqual(NetworkPolicy.delay(base:12, failures:50),90)
    }
}
