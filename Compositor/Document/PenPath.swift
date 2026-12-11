import AppKit

/// One editable anchor in a Pen path. Handles are absolute document-space points.
/// A missing handle makes that side of the segment meet the anchor with a straight tangent.
struct PenAnchor: Equatable {
    var point: CGPoint
    var incoming: CGPoint?
    var outgoing: CGPoint?

    mutating func move(by offset: CGSize) {
        point.x += offset.width
        point.y += offset.height
        if let incoming {
            self.incoming = CGPoint(x: incoming.x + offset.width, y: incoming.y + offset.height)
        }
        if let outgoing {
            self.outgoing = CGPoint(x: outgoing.x + offset.width, y: outgoing.y + offset.height)
        }
    }
}

/// An editable Bézier path in document pixels. It is runtime tool state, not a raster layer:
/// anchors and handles remain editable until the user converts the path to a selection or paint.
struct PenPath: Equatable {
    var anchors: [PenAnchor] = []
    var isClosed = false

    var isEmpty: Bool { anchors.isEmpty }
    var canClose: Bool { anchors.count >= 3 && !isClosed }

    var cgPath: CGPath {
        let path = CGMutablePath()
        guard let first = anchors.first else { return path }
        path.move(to: first.point)
        guard anchors.count > 1 else { return path }
        for index in 0..<(anchors.count - 1) {
            Self.addSegment(from: anchors[index], to: anchors[index + 1], in: path)
        }
        if isClosed {
            Self.addSegment(from: anchors[anchors.count - 1], to: first, in: path)
            path.closeSubpath()
        }
        return path
    }

    mutating func append(_ anchor: PenAnchor) {
        guard !isClosed else { return }
        if let last = anchors.last, hypot(last.point.x - anchor.point.x, last.point.y - anchor.point.y) < 0.01 {
            return
        }
        anchors.append(anchor)
    }

    mutating func close() {
        guard canClose else { return }
        isClosed = true
    }

    mutating func moveAnchor(at index: Int, to point: CGPoint) {
        guard anchors.indices.contains(index), point.x.isFinite, point.y.isFinite else { return }
        var anchor = anchors[index]
        anchor.move(by: CGSize(width: point.x - anchor.point.x, height: point.y - anchor.point.y))
        anchors[index] = anchor
    }

    mutating func moveHandle(at index: Int, incoming: Bool, to point: CGPoint) {
        guard anchors.indices.contains(index), point.x.isFinite, point.y.isFinite else { return }
        if incoming { anchors[index].incoming = point }
        else { anchors[index].outgoing = point }
    }

    mutating func removeAnchor(at index: Int) {
        guard anchors.indices.contains(index) else { return }
        anchors.remove(at: index)
        if anchors.count < 3 { isClosed = false }
    }

    private static func addSegment(from start: PenAnchor, to end: PenAnchor, in path: CGMutablePath) {
        let control1 = start.outgoing ?? start.point
        let control2 = end.incoming ?? end.point
        if control1 == start.point && control2 == end.point {
            path.addLine(to: end.point)
        } else {
            path.addCurve(to: end.point, control1: control1, control2: control2)
        }
    }
}


extension EditorSession {
    /// Adds an anchor, or closes the path when the first anchor is clicked again.
    func addPenAnchor(at point: CGPoint) {
        guard tool == .pen, point.x.isFinite, point.y.isFinite, !isProjectBusy else { return }
        if let first = penPath.anchors.first, penPath.canClose,
           hypot(first.point.x - point.x, first.point.y - point.y) <= 8 / max(viewport.zoom, 0.05) {
            penPath.close()
            penHandleDragIndex = nil
            return
        }
        penPath.append(PenAnchor(point: point))
        penHandleDragIndex = penPath.anchors.isEmpty ? nil : penPath.anchors.count - 1
    }

    /// Pulls a symmetric pair of direction handles from the anchor just placed.
    func dragPenHandle(to point: CGPoint) {
        guard tool == .pen, let index = penHandleDragIndex, penPath.anchors.indices.contains(index),
              point.x.isFinite, point.y.isFinite else { return }
        let anchor = penPath.anchors[index].point
        let incoming = CGPoint(x: anchor.x * 2 - point.x, y: anchor.y * 2 - point.y)
        penPath.moveHandle(at: index, incoming: true, to: incoming)
        penPath.moveHandle(at: index, incoming: false, to: point)
    }

    func finishPenPathAsSelection() {
        guard tool == .pen, penPath.isClosed, penPath.anchors.count >= 3, canEditSelection else { return }
        applySelection(penPath.cgPath, mode: .replace, name: "Pen Path Selection")
    }

    func clearPenPath() {
        penPath = PenPath()
        penHandleDragIndex = nil
    }
}
