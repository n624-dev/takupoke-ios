import SwiftUI

@main
struct ProbeApp: App {
    @State private var count = 0
    init() { if ProcessInfo.processInfo.arguments.contains("--render-widgets") { RenderWidgets.run() } }
    private var orientation: Int {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first?.effectiveGeometry.interfaceOrientation.rawValue ?? 0
    }
    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Home", systemImage: "house") {
                    GeometryReader { proxy in
                        VStack(spacing: 40) {
                            Text("size \(Int(proxy.size.width))x\(Int(proxy.size.height))").accessibilityIdentifier("size")
                            TimelineView(.periodic(from: .now, by: 1)) { _ in
                                Text("orientation \(orientation)").accessibilityIdentifier("orientation")
                            }
                            Text("count \(count)").accessibilityIdentifier("count")
                            Button("Add") { count += 1 }.buttonStyle(.borderedProminent).accessibilityIdentifier("add")
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                Tab("List", systemImage: "list.bullet") { Text("List page").accessibilityIdentifier("list-page") }
                Tab("Timetable", systemImage: "calendar") { Text("Timetable page").accessibilityIdentifier("timetable-page") }
                Tab("Settings", systemImage: "gearshape") { Text("Settings page").accessibilityIdentifier("settings-page") }
            }
        }
    }
}
