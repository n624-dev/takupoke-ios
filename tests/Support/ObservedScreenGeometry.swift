import Foundation

enum ObservedScreenGeometry {
    static func meetsMinimum(_ measured: CGFloat, minimum: CGFloat) -> Bool {
        // A difference of one representable point can come from subtracting two measured edges.
        measured.isFinite && minimum.isFinite && measured >= minimum.nextDown
    }

    static func usable(_ rect: CGRect) -> Bool {
        !rect.isNull && !rect.isInfinite && rect.width > 0 && rect.height > 0
            && [rect.minX, rect.minY, rect.maxX, rect.maxY].allSatisfy(\.isFinite)
    }

    static func windowFrame(containing bar: CGRect, app: CGRect,
                            windows: @autoclosure () -> [CGRect], scale: CGFloat) -> CGRect {
        if contains(bar, in: app, scale: scale) { return app }
        // An iPhone compatibility app can report a local application frame while
        // its actual window and controls use iPad display coordinates.
        let matches = windows().filter { contains(bar, in: $0, scale: scale) }
        // iPadOS 27.2 reports the windowed iPhone app's window twice with the same frame
        // (48192077568). Identical frames are one region; different frames stay ambiguous.
        guard let first = matches.first,
              matches.allSatisfy({ $0 == first }) else { return .null }
        return first
    }

    // Project the original body bounds from one coherent AX observation.
    // Multiple/invalid occluders remain unknown rather than granting visibility.
    static func bodyViewport(app: CGRect, navigation: CGRect, tab: CGRect?,
                             keyboards: [CGRect], footers: [CGRect], requiresKeyboard: Bool = false) -> CGRect {
        guard usable(app), usable(navigation), keyboards.count <= 1, footers.count <= 1,
              !requiresKeyboard || keyboards.count == 1,
              keyboards.allSatisfy(usable), footers.allSatisfy(usable),
              tab.map(usable) ?? true else { return .null }
        var bottom = tab?.minY ?? app.maxY
        if let keyboard = keyboards.first { bottom = min(bottom, keyboard.minY) }
        let body = CGRect(x: app.minX, y: navigation.maxY, width: app.width,
                          height: max(0, bottom - navigation.maxY))
        return excludingFooter(footers.first, from: body)
    }

    // nil means absent. A present footer with unreadable geometry must block
    // visibility until another observation resolves it, including before scrolling.
    static func excludingFooter(_ footer: CGRect?, from viewport: CGRect) -> CGRect {
        guard usable(viewport) else { return .null }
        guard let footer else { return viewport }
        guard usable(footer) else { return .null }
        guard usable(viewport.intersection(footer)) else { return viewport }
        guard footer.minY > viewport.minY else { return .null }
        return CGRect(
            x: viewport.minX, y: viewport.minY, width: viewport.width,
            height: min(viewport.maxY, footer.minY) - viewport.minY
        )
    }

    // Center an observed row with a bounded drag inside the observed body.
    // Unknown geometry remains a search; no stored screen position is used.
    static func scrollDrag(for target: CGRect, in viewport: CGRect) -> (start: CGPoint, end: CGPoint)? {
        guard usable(target), usable(viewport), target.height <= viewport.height,
            target.minX >= viewport.minX, target.maxX <= viewport.maxX,
            target.minY < viewport.minY || target.maxY > viewport.maxY else { return nil }
        let limit = viewport.height / 3
        let offset = max(-limit, min(limit, viewport.midY - target.midY))
        guard offset != 0 else { return nil }
        let start = CGPoint(x: viewport.midX, y: viewport.midY)
        return (start, CGPoint(x: start.x, y: start.y + offset))
    }

    static func horizontalScrollDrag(for target: CGRect, in viewport: CGRect) -> (start: CGPoint, end: CGPoint)? {
        guard usable(target), usable(viewport), target.width <= viewport.width,
              target.minY >= viewport.minY, target.maxY <= viewport.maxY,
              target.minX < viewport.minX || target.maxX > viewport.maxX else { return nil }
        let limit = viewport.width / 3
        let distance = max(-limit, min(limit, viewport.midX - target.midX))
        let start = CGPoint(x: viewport.midX, y: viewport.midY)
        return (start, CGPoint(x: start.x + distance, y: start.y))
    }

    static func visibleScrollStart(for label: CGRect, in viewport: CGRect, offset: CGFloat) -> CGPoint? {
        guard usable(label), usable(viewport), offset.isFinite else { return nil }
        let area = label.intersection(viewport).intersection(viewport.offsetBy(dx: 0, dy: -offset))
        guard usable(area.insetBy(dx: 2, dy: 2)) else { return nil }
        return CGPoint(x: area.midX, y: area.midY)
    }

    static func shortenedUpwardScrollDrag(from label: CGRect, in viewport: CGRect, offset: CGFloat)
        -> (start: CGPoint, end: CGPoint)? {
        guard usable(label), usable(viewport), offset.isFinite, offset < 0 else { return nil }
        let touchable = label.intersection(viewport).insetBy(dx: 2, dy: 2)
        let bounds = viewport.insetBy(dx: 2, dy: 2)
        guard usable(touchable), usable(bounds) else { return nil }
        let start = CGPoint(x: touchable.midX, y: touchable.maxY)
        let endY = bounds.minY
        let distance = start.y - endY
        guard distance >= 40, distance < -offset else { return nil }
        return (start, CGPoint(x: start.x, y: endY))
    }

    private static func alignedPixel(_ value: CGFloat, scale: CGFloat) -> CGFloat? {
        let pixel = (value * scale).rounded()
        let pixelEdge = pixel / scale
        // Measure rounding noise in the observed points. Scaling the difference
        // can turn two representable point steps into three pixel-coordinate steps. A sum of bar
        // frames reached three steps (a viewport edge at 113.00000000000004 on iOS 27, 2026-12-22).
        guard pixelEdge.isFinite, value >= pixelEdge.nextDown.nextDown.nextDown,
              value <= pixelEdge.nextUp.nextUp.nextUp else {
            return nil
        }
        return pixel
    }

    private static func edge(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        alignedPixel(value, scale: scale).map { $0 / scale } ?? value
    }

    static func rowHeightsMatch(_ row: CGRect, reference: CGRect, scale: CGFloat) -> Bool {
        guard scale.isFinite, scale >= 1, usable(row), usable(reference) else { return false }
        func pixelHeight(_ frame: CGRect) -> CGFloat {
            let first = alignedPixel(frame.minY, scale: scale) ?? frame.minY * scale
            let last = alignedPixel(frame.maxY, scale: scale) ?? frame.maxY * scale
            return last - first
        }
        return abs(pixelHeight(row) - pixelHeight(reference)) <= 1
    }

    static func contains(_ frame: CGRect, in viewport: CGRect, scale: CGFloat) -> Bool {
        guard scale.isFinite, scale >= 1,
            [frame, viewport].allSatisfy(usable) else { return false }
        return edge(frame.minX, scale: scale) >= edge(viewport.minX, scale: scale)
            && edge(frame.minY, scale: scale) >= edge(viewport.minY, scale: scale)
            && edge(frame.maxX, scale: scale) <= edge(viewport.maxX, scale: scale)
            && edge(frame.maxY, scale: scale) <= edge(viewport.maxY, scale: scale)
    }

    static func isAbove(_ upper: CGRect, _ lower: CGRect, scale: CGFloat) -> Bool {
        guard scale.isFinite, scale >= 1, usable(upper), usable(lower) else { return false }
        return edge(upper.maxY, scale: scale) <= edge(lower.minY, scale: scale)
    }

    static func containsCardContent(_ content: CGRect, measuredCard: CGRect, nativeCard: CGRect,
                                    in viewport: CGRect, scale: CGFloat) -> Bool {
        guard contains(content, in: measuredCard, scale: scale), usable(nativeCard) else { return false }
        let onScreen = content.offsetBy(dx: nativeCard.minX - measuredCard.minX,
                                        dy: nativeCard.minY - measuredCard.minY)
        return contains(onScreen, in: viewport.intersection(nativeCard), scale: scale)
    }
}
