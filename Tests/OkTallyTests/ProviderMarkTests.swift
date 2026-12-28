import XCTest
@testable import OkTally

final class ProviderMarkTests: XCTestCase {
    /// Um caminho que não se lê vira um quadrado vazio, e a conta fica sem identidade.
    func testEveryLogoIsReadAndFillsItsSquare() throws {
        for mark in ProviderMark.allCases {
            let path = try XCTUnwrap(SVGPath.parse(mark.source), mark.rawValue)
            let box = path.boundingBoxOfPath
            XCTAssertGreaterThan(max(box.width, box.height), 15, "\(mark) \(box)")
            XCTAssertTrue(CGRect(x: -0.2, y: -0.2, width: 24.4, height: 24.4).contains(box), "\(mark) \(box)")
        }
    }

    func testEveryKindHasALogo() {
        for kind in AccountKind.allCases { XCTAssertNotEqual(ProviderMark(kind: kind), .attention) }
    }

    func testLinesAndShortcuts() throws {
        let box = try XCTUnwrap(SVGPath.parse("M2 3h10v5H2z")).boundingBoxOfPath
        XCTAssertEqual(box, CGRect(x: 2, y: 3, width: 10, height: 5))
        // Pares soltos depois do M são linhas, e o "z" volta para o começo.
        let steps = try XCTUnwrap(SVGPath.parse("m1 1 4 0 0 4zm2 2l1 0")).boundingBoxOfPath
        XCTAssertEqual(steps, CGRect(x: 1, y: 1, width: 4, height: 4))
    }

    /// As flags vêm grudadas no número seguinte em quase todo logo minificado.
    func testACircleMadeOfTwoArcs() throws {
        let circle = try XCTUnwrap(SVGPath.parse("M2 12a10 10 0 1020 0 10 10 0 00-20 0z"))
        let box = circle.boundingBoxOfPath
        XCTAssertEqual(box.minX, 2, accuracy: 0.01)
        XCTAssertEqual(box.maxX, 22, accuracy: 0.01)
        XCTAssertEqual(box.minY, 2, accuracy: 0.01)
        XCTAssertEqual(box.maxY, 22, accuracy: 0.01)
        XCTAssertTrue(circle.contains(CGPoint(x: 5.2, y: 5.2)))
        XCTAssertFalse(circle.contains(CGPoint(x: 4, y: 4)))
    }

    func testRepeatedCurvesAndMirroredControls() throws {
        let twice = try XCTUnwrap(SVGPath.parse("M0 0c0 4 4 4 4 0 0-4 4-4 4 0"))
        XCTAssertEqual(twice.currentPoint, CGPoint(x: 8, y: 0))
        let smooth = try XCTUnwrap(SVGPath.parse("M0 0c0 4 4 4 4 0s4-4 4 0"))
        XCTAssertEqual(smooth.boundingBoxOfPath.minY, twice.boundingBoxOfPath.minY, accuracy: 0.01)
    }

    func testGarbageIsRefused() {
        XCTAssertNil(SVGPath.parse("M1"))
        XCTAssertNil(SVGPath.parse("K1 2"))
        XCTAssertNil(SVGPath.parse("M1 1 L x"))
    }
}
