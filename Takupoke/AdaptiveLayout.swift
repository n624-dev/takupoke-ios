import Foundation

/// Layout decisions for iPad and iPhone Duo (#252). They take size classes and geometry only,
/// never the device model or orientation, so the host tests cover every case.
enum AdaptiveLayout {
    enum SizeClass: Equatable { case compact, regular }

    /// The timetable shows its side pane (changes, or the selected lesson) only in a horizontally regular window.
    /// In compact width the details stay in sheets.
    static func usesTimetablePane(horizontal: SizeClass?) -> Bool { horizontal == .regular }

    /// A fold running down a view of `width` (book posture), or nil for a horizontal fold or one outside the view.
    static func verticalFold(_ fold: CGRect?, width: CGFloat) -> CGRect? {
        guard let fold, fold.height > fold.width, fold.minX > 0, fold.maxX < width else { return nil }
        return fold
    }

    static let minimumLinkColumnWidth: CGFloat = 300
    static let maximumLinkColumns = 4

    /// Link rows in columns: one in compact width; in regular width as many as fit (up to four).
    /// A fold running down the middle gets an even count so no row crosses it.
    static func linkColumns(horizontal: SizeClass?, width: CGFloat, verticalFold: Bool) -> Int {
        guard horizontal == .regular, width.isFinite, width > 0 else { return 1 }
        var columns = min(maximumLinkColumns, max(1, Int(width / minimumLinkColumnWidth)))
        if verticalFold && columns % 2 == 1 { columns = columns == 1 ? 2 : columns - 1 }
        return columns
    }
}

/// How the timetable and its side pane share the window (#252).
enum TimetablePaneArrangement: Equatable {
    /// Compact width: the timetable alone; details open in sheets.
    case single
    /// Regular width, flat display: the pane on the trailing side.
    case sideBySide(paneWidth: CGFloat)
    /// Folded like a book: the timetable before the fold, the pane after it.
    case book(mainWidth: CGFloat, gap: CGFloat)
    /// Folded like a laptop (tabletop): the timetable above the fold, the controls and pane below it.
    case tabletop(mainHeight: CGFloat, gap: CGFloat)

    static let minimumPaneWidth: CGFloat = 320
    static let maximumPaneWidth: CGFloat = 420

    var showsPane: Bool { self != .single }
    /// In tabletop the week controls move below the fold with the pane.
    var controlsInPane: Bool { if case .tabletop = self { return true } else { return false } }

    /// The pane, not the timetable, touches the window's trailing edge.
    var paneTakesTrailingEdge: Bool {
        switch self {
        case .sideBySide, .book: return true
        case .single, .tabletop: return false
        }
    }

    /// - Parameter division: the frame of the active fold in the container's coordinates, if any.
    static func resolve(usesPane: Bool, size: CGSize, division: CGRect?) -> Self {
        guard usesPane, size.width > 0, size.height > 0 else { return .single }
        if let fold = division, fold.width > 0 || fold.height > 0 {
            if fold.height > fold.width, fold.minX > 0, fold.maxX < size.width {
                return .book(mainWidth: fold.minX, gap: fold.width)
            }
            if fold.width >= fold.height, fold.minY > 0, fold.maxY < size.height {
                return .tabletop(mainHeight: fold.minY, gap: fold.height)
            }
        }
        let pane = min(maximumPaneWidth, max(minimumPaneWidth, (size.width * 0.36).rounded()))
        // Too narrow for both: keep the timetable whole (details fall back to sheets).
        guard size.width - pane >= minimumPaneWidth else { return .single }
        return .sideBySide(paneWidth: pane)
    }

    /// Frames of the timetable and the pane inside a container of `size`.
    func frames(in size: CGSize) -> (main: CGRect, pane: CGRect?) {
        switch self {
        case .single:
            return (CGRect(origin: .zero, size: size), nil)
        case .sideBySide(let pane):
            let main = max(0, size.width - pane)
            return (CGRect(x: 0, y: 0, width: main, height: size.height),
                    CGRect(x: main, y: 0, width: pane, height: size.height))
        case .book(let main, let gap):
            return (CGRect(x: 0, y: 0, width: main, height: size.height),
                    CGRect(x: main + gap, y: 0, width: max(0, size.width - main - gap), height: size.height))
        case .tabletop(let main, let gap):
            return (CGRect(x: 0, y: 0, width: size.width, height: main),
                    CGRect(x: 0, y: main + gap, width: size.width, height: max(0, size.height - main - gap)))
        }
    }
}
