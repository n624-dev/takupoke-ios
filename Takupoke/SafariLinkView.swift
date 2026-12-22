import SafariServices
import SwiftUI

struct SafariPage: Identifiable {
    let id = UUID()
    let url: URL
}

struct SafariLinkView: UIViewControllerRepresentable {
    let url: URL
    let onDismiss: () -> Void

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = Self.makeController(url: url)
        controller.delegate = context.coordinator
        return controller
    }

    static func makeController(url: URL) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDismiss: onDismiss) }

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let onDismiss: () -> Void

        init(onDismiss: @escaping () -> Void) { self.onDismiss = onDismiss }

        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            onDismiss()
        }
    }
}

/// Presents the browser from a view that is itself inside a sheet (#253). In a `fullScreenCover`, the
/// browser's own close and SwiftUI's dismissal both ran, and the sheet behind was closed as well
/// (CI 50999930755). Presented directly, the browser closes only itself. Place it in a `background`.
struct SafariPresenter: UIViewControllerRepresentable {
    @Binding var page: SafariPage?

    func makeUIViewController(context: Context) -> UIViewController {
        let anchor = UIViewController()
        anchor.view.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIViewController(_ anchor: UIViewController, context: Context) {
        let binding = $page
        context.coordinator.update(page: page, from: anchor) { binding.wrappedValue = nil }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        private var shown: UUID?
        private var browser: SFSafariViewController?
        private var delegate: SafariLinkView.Coordinator?
        private var opening: Task<Void, Never>?

        func update(page: SafariPage?, from anchor: UIViewController, onClose: @escaping () -> Void) {
            guard page?.id != shown else { return }
            shown = page?.id
            opening?.cancel()
            // After the browser's own close, `browser` is already nil and nothing is dismissed twice.
            browser?.dismiss(animated: true)
            browser = nil
            guard let page else { return }
            opening = Task { @MainActor [weak self, weak anchor] in
                // The subject choice can still be closing; UIKit refuses a second presentation meanwhile.
                for _ in 0..<60 {
                    guard !Task.isCancelled, let self, let anchor else { return }
                    if anchor.viewIfLoaded?.window != nil, anchor.presentedViewController == nil {
                        self.present(page.url, from: anchor, onClose: onClose)
                        return
                    }
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
                if !Task.isCancelled { onClose() }
            }
        }

        private func present(_ url: URL, from anchor: UIViewController, onClose: @escaping () -> Void) {
            let browser = SafariLinkView.makeController(url: url)
            let delegate = SafariLinkView.Coordinator { [weak self] in
                self?.browser = nil
                onClose()
            }
            browser.delegate = delegate
            browser.modalPresentationStyle = .fullScreen
            self.delegate = delegate
            self.browser = browser
            anchor.present(browser, animated: true)
        }
    }
}
