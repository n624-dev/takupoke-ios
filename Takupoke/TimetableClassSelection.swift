import SwiftUI

struct TimetablePrimaryClassSelection: View {
    let classes: [String]
    @Binding var value: String
    var setupMode = false
    @AppStorage("timetableInternationalStudent") private var isInternationalStudent = false
    @AppStorage(ArtElective.storageKey) private var artElective = ""

    private var selected: [String] { value.split(separator: "|").map(String.init) }
    private var primary: String { selected.first ?? "" }
    private var additional: String { selected.dropFirst().first ?? "" }

    private var additionalClasses: [String] { classes.filter { TimetableSchedule.compatibleAdditionalClass($0, with: primary) } }

    var body: some View {
        Form {
            if setupMode {
                Section("クラスを選ぶ") {
                    Text("時間割に表示するクラスを選びます。1年生は追加クラスも選べます。")
                }
            }
            Picker("クラス", selection: Binding(get: { primary }, set: { value = $0 })) {
                Text("クラスを選択").tag("")
                if !primary.isEmpty && !classes.contains(primary) {
                    Text("\(TimetableDisplayText.className(primary))（保存済み・現在の資料に該当なし）").tag(primary)
                }
                ForEach(classes, id: \.self) { Text(TimetableDisplayText.className($0)).tag($0) }
            }
            Picker("追加クラス（1年生のみ・任意）", selection: Binding(
                get: { additional },
                set: { value = $0.isEmpty ? primary : primary + "|" + $0 })) {
                Text("追加なし").tag("")
                if !additional.isEmpty && !additionalClasses.contains(additional) {
                    Text("\(TimetableDisplayText.className(additional))（保存済み・現在の資料に該当なし）").tag(additional)
                }
                ForEach(additionalClasses, id: \.self) { Text(TimetableDisplayText.className($0)).tag($0) }
            }
            .disabled(additionalClasses.isEmpty && additional.isEmpty)
            Toggle("留学生向けの授業も表示", isOn: $isInternationalStudent)
            if selected.contains(where: ArtElective.applies) {
                Section {
                    Picker("芸術の選択科目", selection: $artElective) {
                        Text("未選択").tag("")
                        ForEach(ArtElective.allCases, id: \.self) { Text(verbatim: $0.title).tag($0.rawValue) }
                    }
                    .accessibilityIdentifier("art-elective")
                } footer: {
                    Text("選ぶと、ほかの選択科目だけの授業・試験・返却・変更を表示しません。未選択ではすべて表示します。")
                }
            }
        }
        .navigationTitle("クラス")
    }
}

struct TimetableChangeClassSelection: View {
    let classes: [String]
    @Binding var value: String
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    private var selected: Set<String> { Set(draft.split(separator: "|").map(String.init)) }
    private var unavailable: [String] { selected.subtracting(classes).sorted() }
    private var groups: [(year: Int?, classes: [String])] {
        let grouped = Dictionary(grouping: classes) { className in
            className.split(separator: "_").first.flatMap { Int($0) }
        }
        return grouped.sorted { ($0.key ?? Int.max) < ($1.key ?? Int.max) }
            .map { ($0.key, $0.value.sorted()) }
    }

    private func title(for year: Int?) -> String {
        guard let year else {
            return String(localized: "専攻科", comment: "Class selection group for advanced course students.")
        }
        return String(localized: "\(year)年", comment: "Year group in a class selector. Argument is the year of study.")
    }

    var body: some View {
        List {
            Text(String(localized: "\(selected.count)クラス選択中（上限30クラス）", comment: "Selection count and maximum in the timetable changes class selector."))
                .foregroundStyle(.secondary)
            ForEach(groups.indices, id: \.self) { index in
                let group = groups[index]
                Section {
                    ForEach(group.classes, id: \.self) { className in
                        Toggle(TimetableDisplayText.className(className), isOn: Binding(
                            get: { selected.contains(className) },
                            set: { update(className, selected: $0) }))
                            .disabled(!selected.contains(className) && selected.count >= 30)
                    }
                } header: {
                    HStack {
                        Text(title(for: group.year))
                        Spacer()
                        let selectionTitle: LocalizedStringKey = group.classes.allSatisfy(selected.contains) ? "すべて解除" : "すべて選択"
                        Button(selectionTitle) {
                            toggleGroup(group.classes)
                        }
                    }
                }
            }
            if !unavailable.isEmpty {
                Section("保存済み・現在の資料に該当なし") {
                    ForEach(unavailable, id: \.self) { className in
                        Toggle(TimetableDisplayText.className(className), isOn: Binding(
                            get: { selected.contains(className) },
                            set: { update(className, selected: $0) }))
                    }
                }
            }
        }
        .navigationTitle("変更一覧のクラス")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("適用") {
                    value = draft
                    dismiss()
                }
                .disabled(selected.isEmpty)
            }
        }
        .onAppear { draft = value }
    }

    private func update(_ className: String, selected isSelected: Bool) {
        var next = selected
        if isSelected { next.insert(className) } else { next.remove(className) }
        draft = Array(next).sorted().joined(separator: "|")
    }

    private func toggleGroup(_ group: [String]) {
        var next = selected
        if group.allSatisfy(next.contains) {
            next.subtract(group)
        } else {
            for className in group where next.count < 30 { next.insert(className) }
        }
        draft = Array(next).sorted().joined(separator: "|")
    }
}
