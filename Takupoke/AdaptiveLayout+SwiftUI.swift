import SwiftUI

extension AdaptiveLayout {
    static func sizeClass(_ value: UserInterfaceSizeClass?) -> SizeClass? {
        switch value {
        case .regular: return .regular
        case .compact: return .compact
        default: return nil
        }
    }

    /// The active fold of iPhone Duo inside the reading view, in its own coordinates (#252).
    /// The reserved-region API ships with the iOS 27.1 SDK (Swift 6.4, Xcode 27.1 or later);
    /// builds with an older SDK, and older systems, see no fold and keep the flat layout.
    static func activeFold(in proxy: GeometryProxy) -> CGRect? {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            return proxy.reservedRegions(kind: .division).first?.frame
        }
        #endif
        return nil
    }
}

/// Hands its content the vertical fold crossing it, if any, so a custom bar keeps each control
/// on one side of the fold (#252). Standard bars and sheets avoid the fold by themselves.
struct VerticalFoldReader<Content: View>: View {
    @ViewBuilder let content: (CGRect?) -> Content
    @State private var fold: CGRect?

    var body: some View {
        content(fold)
            .onGeometryChange(for: CGRect?.self) { proxy in
                AdaptiveLayout.verticalFold(AdaptiveLayout.activeFold(in: proxy), width: proxy.size.width)
            } action: { fold = $0 }
    }
}

/// Places the timetable and its side pane by a `TimetablePaneArrangement` (#252).
/// One layout for every arrangement keeps the timetable's identity while the window or fold changes.
struct TimetableSplitLayout: Layout {
    let arrangement: TimetablePaneArrangement

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrangement.frames(in: bounds.size)
        for (index, subview) in subviews.enumerated() {
            let frame = index == 0 ? frames.main : (frames.pane ?? .zero)
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }
}

/// Reads the window size and the fold, then lays out the timetable and its pane (#252).
struct TimetableAdaptiveContainer<Main: View, Pane: View>: View {
    let usesPane: Bool
    @Binding var paneShown: Bool
    @ViewBuilder let main: (TimetablePaneArrangement) -> Main
    @ViewBuilder let pane: (TimetablePaneArrangement) -> Pane

    var body: some View {
        GeometryReader { proxy in
            let arrangement = TimetablePaneArrangement.resolve(usesPane: usesPane, size: proxy.size,
                                                               division: AdaptiveLayout.activeFold(in: proxy))
            TimetableSplitLayout(arrangement: arrangement) {
                main(arrangement)
                if arrangement.showsPane {
                    pane(arrangement)
                        .overlay(alignment: .leading) {
                            // Only a stack makes a Divider vertical; alone it is a horizontal line across the pane.
                            if case .sideBySide = arrangement { HStack(spacing: 0) { Divider() }.ignoresSafeArea() }
                        }
                }
            }
            .onAppear { paneShown = arrangement.showsPane }
            .onChange(of: arrangement.showsPane) { _, shown in paneShown = shown }
        }
    }
}
