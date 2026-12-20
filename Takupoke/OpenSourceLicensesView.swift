import SwiftUI

private enum OpenSourceLicense: String, CaseIterable, Identifiable {
    case zipFoundation = "ZIPFoundation"
    case denpaSchedule = "denpa-schedule-csv"
    case grdb = "GRDB"
    case llama = "llama.cpp"
    case coreAI = "CoreAI"
    case xgrammar = "XGrammar"
    case picojson = "picojson"
    case dlpack = "DLPack"
    case transformers = "SwiftTransformers"
    case jinja = "Jinja"
    case collections = "SwiftCollections"
    case crypto = "SwiftCrypto"
    case boringSSL = "BoringSSL"
    case yyjson = "yyjson"
    case huggingFace = "SwiftHuggingFace"
    case eventSource = "EventSource"

    var id: String { rawValue }
    var title: String { self == .grdb ? "GRDB.swift" : rawValue }

    var text: String? {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "txt", subdirectory: "LicenseDocuments"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        return text
    }
}

struct OpenSourceLicensesView: View {
    var body: some View {
        List(OpenSourceLicense.allCases) { license in
            NavigationLink(license.title) {
                ScrollView {
                    Group {
                        if let text = license.text {
                            Text(text).font(.footnote)
                        } else {
                            InlineWarning("ライセンス情報を読み取れません。")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding()
                }
                .navigationTitle(license.title)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .navigationTitle("オープンソースライセンス")
        // The large title cut the name off (#237 release review); the license text needs the room anyway.
        .navigationBarTitleDisplayMode(.inline)
    }
}
