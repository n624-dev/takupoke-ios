import SwiftUI
import PDFKit
import UIKit
import UniformTypeIdentifiers

struct SavedPDFView: View {
    let url: URL
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var loaded: (url: URL, document: PDFDocument?)?

    var body: some View {
        NavigationStack {
            Group {
                if let loaded, loaded.url == url {
                    if let document = loaded.document, !document.isLocked, document.pageCount > 0 {
                        LocalPDFCanvas(document: document)
                            .accessibilityIdentifier("saved-pdf-document")
                    } else {
                        ScrollView {
                            InlineWarning("PDFを開けませんでした。元の画面に戻ってファイルを確認してください。")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                        }
                    }
                } else {
                    LoadingRow(title: "PDFを読み込み中⋯")
                }
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { dismiss() } } }
            .task(id: url) { loaded = (url, PDFDocument(url: url)) }
        }
    }
}
private struct LocalPDFCanvas: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayBox = .cropBox
        view.autoScales = true
        view.document = document
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}
