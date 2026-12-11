import AppKit

/// One editable anchor in a Pen path. Handles are absolute document-space points.
/// A missing handle makes that side of the segment meet the anchor with a straight tangent.
nonisolated struct PenAnchor: Codable, Equatable, Sendable {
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
nonisolated struct PenPath: Codable, Equatable, Sendable {
    /// Reject corrupt or unreasonable path payloads before a project is installed.
    static let maximumAnchorCount = 100_000
    static let maximumCoordinateMagnitude: CGFloat = 1_000_000

    private static func isSafe(_ point: CGPoint) -> Bool {
        point.x.isFinite && point.y.isFinite
            && abs(point.x) <= Self.maximumCoordinateMagnitude
            && abs(point.y) <= Self.maximumCoordinateMagnitude
    }

    var isValid: Bool {
        guard anchors.count <= Self.maximumAnchorCount,
              !isClosed || anchors.count >= 3 else { return false }
        return anchors.allSatisfy { anchor in
            Self.isSafe(anchor.point)
                && (anchor.incoming.map(Self.isSafe) ?? true)
                && (anchor.outgoing.map(Self.isSafe) ?? true)
        }
    }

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
        guard !isClosed, anchors.count < Self.maximumAnchorCount,
              Self.isSafe(anchor.point),
              anchor.incoming.map(Self.isSafe) ?? true,
              anchor.outgoing.map(Self.isSafe) ?? true else { return }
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
        guard anchors.indices.contains(index), Self.isSafe(point) else { return }
        var anchor = anchors[index]
        anchor.move(by: CGSize(width: point.x - anchor.point.x, height: point.y - anchor.point.y))
        guard Self.isSafe(anchor.point),
              anchor.incoming.map(Self.isSafe) ?? true,
              anchor.outgoing.map(Self.isSafe) ?? true else { return }
        anchors[index] = anchor
    }

    mutating func moveHandle(at index: Int, incoming: Bool, to point: CGPoint, symmetric: Bool = false) {
        guard anchors.indices.contains(index), Self.isSafe(point) else { return }
        let anchor = anchors[index].point
        let opposite = CGPoint(x: anchor.x * 2 - point.x, y: anchor.y * 2 - point.y)
        guard !symmetric || Self.isSafe(opposite) else { return }
        if incoming {
            anchors[index].incoming = point
            if symmetric { anchors[index].outgoing = opposite }
        } else {
            anchors[index].outgoing = point
            if symmetric { anchors[index].incoming = opposite }
        }
    }

    mutating func removeAnchor(at index: Int) {
        guard anchors.indices.contains(index) else { return }
        anchors.remove(at: index)
        if anchors.count < 3 { isClosed = false }
    }

    func offset(x: CGFloat, y: CGFloat) -> PenPath {
        var result = self
        for index in result.anchors.indices {
            result.anchors[index].move(by: CGSize(width: x, height: y))
        }
        return result
    }

    func scaled(x: CGFloat, y: CGFloat) -> PenPath {
        var result = self
        for index in result.anchors.indices {
            func scale(_ point: CGPoint) -> CGPoint {
                CGPoint(x: point.x * x, y: point.y * y)
            }
            result.anchors[index].point = scale(result.anchors[index].point)
            result.anchors[index].incoming = result.anchors[index].incoming.map(scale)
            result.anchors[index].outgoing = result.anchors[index].outgoing.map(scale)
        }
        return result
    }

    func quarterTurned(clockwise: Bool, canvas: CGSize) -> PenPath {
        var result = self
        func turn(_ point: CGPoint) -> CGPoint {
            clockwise
                ? CGPoint(x: canvas.height - point.y, y: point.x)
                : CGPoint(x: point.y, y: canvas.width - point.x)
        }
        for index in result.anchors.indices {
            result.anchors[index].point = turn(result.anchors[index].point)
            result.anchors[index].incoming = result.anchors[index].incoming.map(turn)
            result.anchors[index].outgoing = result.anchors[index].outgoing.map(turn)
        }
        return result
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
        let previousAnchorCount = penPath.anchors.count
        penPath.append(PenAnchor(point: point))
        // append() can reject duplicate or out-of-range points. Only arm handle dragging
        // when this mouse press actually created a new anchor.
        penHandleDragIndex = penPath.anchors.count > previousAnchorCount
            ? penPath.anchors.count - 1
            : nil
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

    func closePenPath() {
        guard penPath.canClose else { return }
        beginEdit("Close Pen Path")
        penPath.close()
        penHandleDragIndex = nil
        endEdit()
    }

    func clearPenPath() {
        guard !penPath.isEmpty else { return }
        beginEdit("Clear Pen Path")
        penPath = PenPath()
        penHandleDragIndex = nil
        endEdit()
    }

    /// Renders the current path to a new pixel layer. The vector path stays available for
    /// further edits; fill requires a closed path, while stroke also works on open paths.
    func commitPenPath(fill: Bool) {
        guard tool == .pen, canEditLayers, penPath.anchors.count >= (fill ? 3 : 2),
              !penPath.isEmpty, !isProjectBusy else { return }
        if fill && !penPath.isClosed { return }
        let path = penPath.cgPath
        let strokeWidth = CGFloat(min(max(penStrokeWidth.isFinite ? penStrokeWidth : 4, 0.25), 200))
        let bleed: CGFloat = fill ? 1 : strokeWidth / 2 + 2
        let rect = path.boundingBoxOfPath.insetBy(dx: -bleed, dy: -bleed).integral
        guard rect.width >= 1, rect.height >= 1,
              rect.width * rect.height <= CGFloat(Self.maxShapePixels) else {
            brushError = "That path is too large to render."
            return
        }
        do {
            let context = try BrushRaster.context(width: Int(rect.width), height: Int(rect.height), mask: false)
            context.translateBy(x: -rect.minX, y: -rect.minY)
            context.addPath(path)
            let color = CGColor(srgbRed: foregroundColor.red, green: foregroundColor.green,
                                blue: foregroundColor.blue, alpha: 1)
            if fill {
                context.setFillColor(color)
                context.fillPath()
            } else {
                context.setStrokeColor(color)
                context.setLineWidth(strokeWidth)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.strokePath()
            }
            guard let image = context.makeImage() else { throw ExportError.render }
            addPixelLayer(image, at: rect.origin, name: fill ? "Pen Fill" : "Pen Stroke",
                          editName: fill ? "Fill Path" : "Stroke Path", dropsSelection: false)
        } catch {
            brushError = error.localizedDescription
        }
    }
}
