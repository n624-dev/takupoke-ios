import SwiftUI

enum UsageHelpTopic: String, CaseIterable, Identifiable {
    case gettingStarted, timetable, links, updates, troubleshooting
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .gettingStarted: return "はじめに"
        case .timetable: return "時間割を見る"
        case .links: return "リンクを使う"
        case .updates: return "更新と通知"
        case .troubleshooting: return "困ったとき"
        }
    }
    var icon: String {
        switch self {
        case .gettingStarted: return "list.number"
        case .timetable: return "calendar"
        case .links: return "link"
        case .updates: return "bell"
        case .troubleshooting: return "questionmark.circle"
        }
    }
}

struct UsageHelpView: View {
    var body: some View {
        List(UsageHelpTopic.allCases) { topic in
            NavigationLink { UsageHelpTopicView(topic: topic) } label: {
                Label {
                    Text(topic.title)
                } icon: {
                    Image(systemName: topic.icon)
                }
            }
        }
        .navigationTitle("使い方")
    }
}

struct UsageHelpTopicView: View {
    let topic: UsageHelpTopic

    var body: some View {
        List {
            switch topic {
            case .gettingStarted: gettingStarted
            case .timetable: timetable
            case .links: links
            case .updates: updates
            case .troubleshooting: troubleshooting
            }
        }
        .navigationTitle(Text(topic.title))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var gettingStarted: some View {
        Group {
            Section {
                Text("「設定」→「初期設定」を開くと、次の1〜6をその場で順番に進められます。")
            }
            Section("1. データを取得する") {
                Text("リンク一覧とシラバスは自動で取得します。学内限定のデータは、学内ネットワークに接続しているときに取得します。")
                Text("授業時刻は、たくポケの「設定」→「リンク・シラバス・授業時刻」で「学校アカウントで取得」を押して取得します。")
                Text("科目・教員・教室の略称は、時間割ファイルとシラバスから正式名称がわかる場合に、正式名称で表示します。")
            }
            Section("2. OneDriveを準備する") {
                Text("学習タブの「リンク」で「デンパポータル ファイル一覧」を開き、「ドキュメント」の右にある「⋯」から「OneDrive へのショートカットの追加」を選びます。追加先は「ショートカット」と「マイ ファイル」のどちらでも構いません。")
                OneDriveDeviceInstructions()
                Text("低電力モードではバックグラウンド更新が停止します。")
            }
            Section("3. 時間割ファイルを選ぶ") {
                Text("「設定」→「時間割ファイル」で通常時間割のPDFと時間割変更のExcelファイルを選びます。選択後、自動で解析します。")
                Text("試験時間割・試験返却時間割のPDFは、手元にある場合に選んでください。")
            }
            Section("4. クラスを選ぶ") {
                Text("「設定」→「クラス」で表示するクラスを選びます。時間割タブの「クラス」からも変更できます。")
                Text("1年生は追加クラスと、芸術の選択科目も選べます。留学生向けの授業を見る場合は「留学生向けの授業も表示」をオンにします。")
            }
            Section("5. 通知をオンにする") {
                Text("時間割変更や試験の更新を知らせてほしい場合は、「設定」→「通知」でオンにします。")
            }
            Section("6. 学校行事を取得する") {
                Text("「設定」→「学校行事」で年度を確認し、「学校行事を取得」を押します。年度が空欄なら現在の学校年度を使います。")
            }
        }
    }

    private var timetable: some View {
        Group {
            Section("今日の予定") {
                Text("ホームに今日の授業と行事を表示します。授業を押すと詳細を確認できます。")
                Text("「時間割を見る」を押すと、今日を含む週を開きます。終了した授業も表示されます。")
            }
            Section("週の時間割") {
                Text("「前週」「翌週」で週を移動します。週の日付を押すと、カレンダーから移動先を選べます。")
                Text("授業カードを押すと、科目・教員・教室・時刻を確認できます。連続する授業は1つのカードにまとめます。")
            }
            Section("時間割変更") {
                Text("「変更」をオンにすると、時間割変更を反映して表示します。ホームの今日の予定にはいつも反映します。")
                Text("週の時間割の下に変更一覧があります。「今日以降」「この週」「全件」で絞り込めます。")
            }
            Section("個人予定") {
                Text("「設定」→「個人予定」で連携をオンにしてカレンダーを選ぶと、端末のカレンダーの予定を時間割に重ねて表示します。「URLで追加」でカレンダーの共有URLを、「ファイルを追加」で.icsファイルを追加して、予定を表示することもできます。")
                Text("授業と重なる予定は、時間に合わせた四角で上に重なります。始まりと終わりが授業とちょうど同じ予定は、授業を枠で囲みます（複数の授業にまたがる予定も同じです）。「個人予定」をオフにすると、授業の上には細い枠だけが残ります。四角や日付の下の予定を押すと、その日の予定をすべて確認できます。")
                Text("始まりと終わりが授業とちょうど同じ予定は、「設定」→「個人予定」の「授業とぴったりの予定」で、枠の代わりに塗りつぶしにもできます。「表示する場所」の「ウィジェット」をオンにすると、個人予定を「今日の予定」と「今週の時間割」のウィジェットにも表示します。")
            }
        }
    }

    private var links: some View {
        Group {
            Section("シラバス") {
                Text("学習タブの「シラバス」で、クラスの学科と学年の科目を確認できます。ほかの学年は上の切り替えで選びます。")
                Text("時間割やホームの授業を押して「シラバスを開く」を選ぶと、その科目を開きます。")
                Text("学科はクラスから決まります。「設定」→「シラバスの学科」で選んだ学科があれば、そちらを優先します。1年生は追加クラスで学科を選べます。")
            }
            Section("リンクを開く") {
                Text("学習タブの「リンク」を開き、リンクを押します。検索欄から名前を探せます。")
                Text("「設定」→「リンクの開き方」で、アプリ内かデフォルトのブラウザかを選びます。")
                Text("リンクを長押しすると、設定と逆の開き方も選べます。アプリ内で開けるのはHTTPSのリンクです。")
                Text("「設定」→「シラバスの学科」で入学年度に合う学科を選ぶと、高専Webシラバスをその学科・当年で開きます。選択しなければ元のリンクを開きます。")
            }
            Section("お気に入り・色・非表示") {
                Text("リンクを長押しして「お気に入りに追加」「色を変更」「非表示」を選びます。お気に入りはホームにも表示されます。")
                Text("非表示にしたリンクは、「リンク」の画面右上の非表示アイコンから「再表示」で戻せます。")
            }
        }
    }

    private var updates: some View {
        Group {
            Section("ファイルと学校行事") {
                Text("選択済みファイルは、起動時・アプリへ戻ったとき・表示中に変更が届いたときに確認します。内容が変わると自動で解析します。")
                Text("取得済み年度の学校行事も自動で更新を確認します。")
            }
            Section("リンク・シラバス・授業時刻") {
                Text("リンク一覧とシラバスは自動で更新します。授業時刻は、更新があるとホームに案内が出ます。案内を押し、「更新を確認」から学校アカウントで取得します。")
            }
            Section("通知") {
                Text("「設定」→「通知」で、種類ごとにオン・オフを切り替えます。")
                Text("時間割変更：今日以降の、選択中クラスに関係する変更を通知します。")
                Text("試験・返却：選択済みPDFが更新され、解析に成功すると通知します。")
                Text("初回の取り込みは通知せず、その後の変更を通知します。")
            }
            Section("バックグラウンドの確認") {
                Text("アプリを開いていない間も更新を確認します。実行時期はiOSが決めます。ロック中で保存データを読めない場合は、次の確認へ持ち越します。")
            }
            Section("4月・10月の切り替え") {
                Text("4月1日・10月1日の切替後、端末に保存した学校ファイル・解析結果・リンク一覧・シラバスの科目データ・授業時刻を削除します。")
                Text("ファイルを選び直し、学校アカウントで授業時刻を取得し直してください。リンク一覧とシラバスは自動で取得し直します。クラスやお気に入りなどの個人設定は引き継ぎます。")
            }
        }
    }

    private var troubleshooting: some View {
        Group {
            Section("ファイルが更新されない") {
                Text("1. OneDriveを開いて、対象ファイルの同期状況を確認します。")
                Text("2. iPhoneの「ファイル」で対象ファイルを開き、たくポケへ戻ります。")
                Text("3. 読み取れない場合は「設定」→「時間割ファイル」で選び直します。")
                Text("最新版が届く時期はOneDriveの同期状況によって異なります。")
            }
            Section("解析に失敗する") {
                Text("「時間割ファイル」の「詳細を見る」でエラーを確認します。ファイルを確認した後、「解析する」を押してください。")
                Text("失敗した場合も選択したファイルを保持し、前回の正常な結果があれば使い続けます。")
            }
            Section("時間割変更の日付がおかしい") {
                Text("「時間割ファイル」→「時間割変更」の「詳細を見る」で補完年度を確認します。年のない日付に使う学校年度です。")
                Text("空欄なら現在の学校年度を使います。2026年度の場合、1〜3月の日付は2027年として扱います。")
                Text("年度を変更したら「解析する」を押します。")
            }
            Section("ファイル選択が消えた") {
                Text("4月1日・10月1日の半期切替後は、ファイルの再選択が必要です。")
                Text("「設定」→「初期設定」から、データの取得とファイルの選択をやり直せます。途中で「あとで設定」を押して終了できます。")
            }
        }
    }
}
