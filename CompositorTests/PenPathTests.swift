import AppKit
import Testing
@testable import Compositor

struct PenPathTests {
    @Test func straightAnchorsProduceAnOpenPath() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 10, y: 20)))
        path.append(PenAnchor(point: CGPoint(x: 40, y: 50)))
        #expect(path.anchors.count == 2)
        #expect(!path.isClosed)
        #expect(path.cgPath.boundingBoxOfPath == CGRect(x: 10, y: 20, width: 30, height: 30))
    }

    @Test func handlesProduceACubicBezierSegment() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 0, y: 0), outgoing: CGPoint(x: 0, y: 50)))
        path.append(PenAnchor(point: CGPoint(x: 100, y: 0), incoming: CGPoint(x: 100, y: 50)))
        let bounds = path.cgPath.boundingBoxOfPath
        #expect(bounds.minY == 0)
        #expect(bounds.maxY > 30)
        #expect(bounds.maxX == 100)
    }

    @Test func closedPathReturnsToItsFirstAnchor() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 0, y: 0)))
        path.append(PenAnchor(point: CGPoint(x: 100, y: 0)))
        path.append(PenAnchor(point: CGPoint(x: 50, y: 100)))
        #expect(path.canClose)
        path.close()
        #expect(path.isClosed)
        #expect(!path.canClose)
        #expect(path.cgPath.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 100, height: 100))
    }

    @Test func pathRoundTripsThroughCodable() throws {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 12, y: 24),
                              incoming: CGPoint(x: 4, y: 24), outgoing: CGPoint(x: 20, y: 24)))
        path.append(PenAnchor(point: CGPoint(x: 80, y: 40)))
        path.append(PenAnchor(point: CGPoint(x: 48, y: 96)))
        path.close()
        #expect(path.isClosed)

        let data = try JSONEncoder().encode(path)
        let restored = try JSONDecoder().decode(PenPath.self, from: data)
        #expect(restored == path)
        #expect(restored.isClosed)
        #expect(restored.cgPath.boundingBoxOfPath == path.cgPath.boundingBoxOfPath)
    }

    @Test func movingAnAnchorKeepsItsHandlesAttached() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 10, y: 10),
                              incoming: CGPoint(x: 5, y: 10), outgoing: CGPoint(x: 15, y: 10)))
        path.moveAnchor(at: 0, to: CGPoint(x: 30, y: 40))
        #expect(path.anchors[0].point == CGPoint(x: 30, y: 40))
        #expect(path.anchors[0].incoming == CGPoint(x: 25, y: 40))
        #expect(path.anchors[0].outgoing == CGPoint(x: 35, y: 40))
    }
    @Test func canvasOffsetAndImageScaleTransformAnchorsAndHandles() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 10, y: 20),
                              incoming: CGPoint(x: 5, y: 15), outgoing: CGPoint(x: 15, y: 25)))
        let offset = path.offset(x: 7, y: -3)
        #expect(offset.anchors[0].point == CGPoint(x: 17, y: 17))
        #expect(offset.anchors[0].incoming == CGPoint(x: 12, y: 12))
        #expect(offset.anchors[0].outgoing == CGPoint(x: 22, y: 22))

        let scaled = offset.scaled(x: 2, y: 3)
        #expect(scaled.anchors[0].point == CGPoint(x: 34, y: 51))
        #expect(scaled.anchors[0].incoming == CGPoint(x: 24, y: 36))
        #expect(scaled.anchors[0].outgoing == CGPoint(x: 44, y: 66))
    }

    @Test func quarterTurnTransformsAnchorsAndHandles() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 10, y: 20),
                              incoming: CGPoint(x: 5, y: 15), outgoing: CGPoint(x: 15, y: 25)))
        let clockwise = path.quarterTurned(clockwise: true, canvas: CGSize(width: 100, height: 80))
        #expect(clockwise.anchors[0].point == CGPoint(x: 60, y: 10))
        #expect(clockwise.anchors[0].incoming == CGPoint(x: 65, y: 5))
        #expect(clockwise.anchors[0].outgoing == CGPoint(x: 55, y: 15))

        let counterclockwise = path.quarterTurned(clockwise: false, canvas: CGSize(width: 100, height: 80))
        #expect(counterclockwise.anchors[0].point == CGPoint(x: 20, y: 90))
        #expect(counterclockwise.anchors[0].incoming == CGPoint(x: 15, y: 95))
        #expect(counterclockwise.anchors[0].outgoing == CGPoint(x: 25, y: 85))
    }

    @Test func appendRejectsNonFiniteCoordinates() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: CGFloat.nan, y: 10)))
        #expect(path.isEmpty)
        #expect(path.isValid)
        #expect(PenPath().isValid)
    }

    @Test func editsRejectCoordinatesOutsideTheSupportedRange() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 10, y: 20),
                              incoming: CGPoint(x: 5, y: 20), outgoing: CGPoint(x: 15, y: 20)))
        let original = path

        path.append(PenAnchor(point: CGPoint(x: PenPath.maximumCoordinateMagnitude + 1, y: 0)))
        #expect(path == original)

        path.moveAnchor(at: 0, to: CGPoint(x: PenPath.maximumCoordinateMagnitude + 1, y: 0))
        #expect(path == original)

        path.moveHandle(at: 0, incoming: true,
                        to: CGPoint(x: PenPath.maximumCoordinateMagnitude + 1, y: 0))
        #expect(path == original)

        path.moveHandle(at: 0, incoming: true, to: CGPoint(x: -PenPath.maximumCoordinateMagnitude, y: 20),
                        symmetric: true)
        #expect(path == original)
        #expect(path.isValid)
    }


    @Test func movingAHandleKeepsOppositeHandleSymmetricWhenRequested() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 10, y: 10),
                              incoming: CGPoint(x: 0, y: 10), outgoing: CGPoint(x: 20, y: 10)))
        path.moveHandle(at: 0, incoming: false, to: CGPoint(x: 10, y: 25), symmetric: true)
        #expect(path.anchors[0].outgoing == CGPoint(x: 10, y: 25))
        #expect(path.anchors[0].incoming == CGPoint(x: 10, y: -5))

        path.moveHandle(at: 0, incoming: true, to: CGPoint(x: 2, y: 4), symmetric: false)
        #expect(path.anchors[0].incoming == CGPoint(x: 2, y: 4))
        #expect(path.anchors[0].outgoing == CGPoint(x: 10, y: 25))
    }

    @Test func removingAnAnchorReopensAClosedPathWhenTooFewRemain() {
        var path = PenPath()
        path.append(PenAnchor(point: CGPoint(x: 0, y: 0)))
        path.append(PenAnchor(point: CGPoint(x: 100, y: 0)))
        path.append(PenAnchor(point: CGPoint(x: 50, y: 100)))
        path.close()

        path.removeAnchor(at: 1)
        #expect(path.anchors.count == 2)
        #expect(!path.isClosed)
        #expect(path.isValid)

        path.removeAnchor(at: 0)
        #expect(path.anchors.count == 1)
        #expect(path.isValid)
    }
}