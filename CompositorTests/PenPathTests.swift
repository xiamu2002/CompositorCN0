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
        path.close()
        let data = try JSONEncoder().encode(path)
        let restored = try JSONDecoder().decode(PenPath.self, from: data)
        #expect(restored == path)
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
}
