import SwiftUI

/// Keep the indicator and its label centered independently of the cancel button.
struct LoadingRow: View {
    private let title: Text
    private let cancel: (() -> Void)?

    init(title: LocalizedStringKey, cancel: (() -> Void)? = nil) {
        self.title = Text(title)
        self.cancel = cancel
    }

    init(verbatimTitle: String, cancel: (() -> Void)? = nil) {
        self.title = Text(verbatim: verbatimTitle)
        self.cancel = cancel
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ProgressView()
                title
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            if let cancel { Button("中止", action: cancel) }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 8)
    }
}

/// The message label keeps the same Dynamic Type style in lists, grids and details.
struct InlineWarning: View {
    private let message: Text

    init(_ message: LocalizedStringKey) { self.message = Text(message) }

    init(verbatim message: String) { self.message = Text(verbatim: message) }

    var body: some View {
        Label {
            message
        } icon: {
            Image(systemName: "exclamationmark.triangle")
        }
            .font(.callout)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}
