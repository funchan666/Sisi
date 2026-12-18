import XCTest
@testable import Sisi

final class ContinuityTests: XCTestCase {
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
