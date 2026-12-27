import XCTest

final class ClassifiedPhotosTests: XCTestCase {
    func testOnlyClassifiedsAndNotCars() {
        XCTAssertTrue(ClassifiedPhotos.on(.classifieds))
        XCTAssertFalse(ClassifiedPhotos.on(.classifieds, itemType: CarLogic.type))
        XCTAssertFalse(ClassifiedPhotos.on(.rooms))
    }

    func testNeverMoreThanFour() {
        XCTAssertEqual(ClassifiedPhotos.add([1, 2, 3], picked: [4, 5, 6]), [1, 2, 3, 4])
        XCTAssertEqual(ClassifiedPhotos.add([1], picked: [2]), [1, 2])
    }

    func testOldPostsCountTheirOnePhoto() {
        XCTAssertEqual(ClassifiedPhotos.countOf(nil, hasPhoto: true), 1)
        XCTAssertEqual(ClassifiedPhotos.countOf(nil, hasPhoto: false), 0)
        XCTAssertEqual(ClassifiedPhotos.countOf(NSNumber(value: 3), hasPhoto: true), 3)
    }

    func testUnusedSlotsAreRemoved() {
        XCTAssertEqual(ClassifiedPhotos.leftover(saved: 2, before: 4), [3, 4])
        XCTAssertEqual(ClassifiedPhotos.leftover(saved: 0, before: 3), [2, 3])
        XCTAssertTrue(ClassifiedPhotos.leftover(saved: 4, before: 2).isEmpty)
    }
}
