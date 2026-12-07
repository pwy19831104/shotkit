import XCTest
@testable import ShotKit

final class ProEntitlementsTests: XCTestCase {

    func testLookFreeBoundary() {
        XCTAssertTrue(ProEntitlements.isLookFree(index: 0))
        XCTAssertTrue(ProEntitlements.isLookFree(index: 1))
        XCTAssertFalse(ProEntitlements.isLookFree(index: 2))
        XCTAssertFalse(ProEntitlements.isLookFree(index: 10))
    }

    func testEffectiveBatchLimit() {
        XCTAssertEqual(ProEntitlements.effectiveBatchLimit(isPro: false), 3)
        XCTAssertEqual(ProEntitlements.effectiveBatchLimit(isPro: true), 20)
    }

    func testEffectiveLibraryLimit() {
        XCTAssertEqual(ProEntitlements.effectiveLibraryLimit(isPro: false), 100)
        XCTAssertEqual(ProEntitlements.effectiveLibraryLimit(isPro: true), 1000)
    }

    func testTiersAreWellFormed() {
        XCTAssertEqual(ProEntitlements.tiers.count, 2)
        XCTAssertEqual(ProEntitlements.freeTier.name, "免费")
        XCTAssertEqual(ProEntitlements.proTier.name, "Pro")
        XCTAssertFalse(ProEntitlements.freeTier.features.isEmpty)
        XCTAssertTrue(ProEntitlements.proTier.features.count > ProEntitlements.freeTier.features.count)
        XCTAssertNotEqual(ProEntitlements.freeTier.id, ProEntitlements.proTier.id)
    }
}
