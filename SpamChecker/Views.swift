import SwiftUI
import UIKit
import CallKit

struct MailCheckView: View {
    @EnvironmentObject private var store: AppStore
    @State private var sender = ""
    @State private var bodyText = ""
    @State private var result: (Risk, [String])?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("auメールから本文をコピーして貼り付けてください。検査内容はこのiPhone内だけで処理します。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    TextField("送信元メールアドレス（任意）", text: $sender).textInputAutocapitalization(.never).keyboardType(.emailAddress)
                    TextEditor(text: $bodyText).frame(minHeight: 170)
                    Button("端末内で検査") { inspect() }.buttonStyle(.borderedProminent).disabled(bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: { Text("メールを検査") }
                if let result { RiskCard(risk: result.0, reasons: result.1) }
                Section("安全に使うために") { Text("判定は日本語の典型的な詐欺表現とURL形式を使う簡易チェックです。安全判定でも本物とは限りません。リンクを開かず、公式アプリや公式サイトで確認してください。") }
            }
            .navigationTitle("メール検査")
        }
    }

    private func inspect() {
        let verdict = LocalChecker.inspect(sender: sender, body: bodyText)
        result = verdict
        let title = sender.isEmpty ? String(bodyText.prefix(40)) : sender
        store.add(CheckRecord(kind: "メール", title: title, risk: verdict.0, details: verdict.1))
        if verdict.0 == .high { store.notifyDanger(title) }
    }
}

struct RiskCard: View {
    let risk: Risk
    let reasons: [String]
    private var color: Color { risk == .high ? .red : risk == .medium ? .orange : .green }
    var body: some View {
        Section("判定結果") {
            Label("危険度：\(risk.rawValue)", systemImage: risk == .high ? "exclamationmark.shield.fill" : "checkmark.shield")
                .font(.headline).foregroundStyle(color)
            ForEach(reasons, id: \.self) { Text("• " + $0).font(.subheadline) }
        }
    }
}

struct PhoneCheckView: View {
    @EnvironmentObject private var store: AppStore
    @State private var number = ""
    @State private var search = false

    var body: some View {
        NavigationStack {
            Form {
                Section("電話番号を調べる") {
                    Text("番号を入力すると無料のウェブ検索を開きます。検索サイトへ番号が送信されるため、開く前に確認できます。着信中のリアルタイム検索には対応しません。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    TextField("電話番号", text: $number).keyboardType(.phonePad)
                    Button("番号をウェブ検索") { search = true }.disabled(number.filter(\.isNumber).count < 8)
                    Button("迷惑電話として登録") { store.addToBlacklist(number); record() }.tint(.red).disabled(number.filter(\.isNumber).count < 8)
                }
                Section("自分のブラックリスト（\(store.blacklist.count)件）") {
                    if store.blacklist.isEmpty { Text("登録した番号はありません").foregroundStyle(.secondary) }
                    ForEach(store.blacklist, id: \.self) { value in
                        HStack { Text(value); Spacer(); Button("削除", role: .destructive) { store.removeFromBlacklist(value) } }
                    }
                }
            }
            .navigationTitle("電話番号検索")
            .onChange(of: search) { opened in
                guard opened else { return }
                record()
                var components = URLComponents(string: "https://www.google.com/search")
                components?.queryItems = [URLQueryItem(name: "q", value: "電話番号 迷惑電話 \(number)")]
                if let url = components?.url { UIApplication.shared.open(url) }
                search = false
            }
        }
    }

    private func record() {
        store.add(CheckRecord(kind: "電話", title: number, risk: store.blacklist.contains(LocalChecker.normalizedPhone(number)) ? .high : .medium, details: ["検索サイトや個人の投稿情報は正確性を確認してください"]))
    }
}

struct HistoryView: View {
    @EnvironmentObject private var store: AppStore
    private var monthItems: [CheckRecord] { store.records.filter { Calendar.current.isDate($0.date, equalTo: Date(), toGranularity: .month) } }
    var body: some View {
        NavigationStack {
            List {
                Section("今月のセキュリティレポート") {
                    LabeledContent("検査件数", value: "\(monthItems.count)件")
                    LabeledContent("高リスク", value: "\(monthItems.filter { $0.risk == .high }.count)件")
                    LabeledContent("中リスク", value: "\(monthItems.filter { $0.risk == .medium }.count)件")
                }
                Section("検査履歴") {
                    if store.records.isEmpty { Text("検査履歴はありません").foregroundStyle(.secondary) }
                    ForEach(store.records) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text(item.kind).font(.caption).foregroundStyle(.secondary); Text("危険度：\(item.risk.rawValue)").font(.caption).bold() }
                            Text(item.title).lineLimit(1)
                            Text(item.date.formatted(date: .numeric, time: .shortened)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }.navigationTitle("履歴とレポート")
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        NavigationStack {
            Form {
                Section("電話の着信識別") {
                    Toggle("ブラックリストを着信拒否に同期", isOn: $store.autoBlock)
                    Text("初期設定はOFFです。ONにした後も、設定アプリの「電話 ＞ 着信拒否設定と着信ID」でこのアプリを有効にしてください。対象は登録済み番号のみです。")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("iOSの着信識別設定を開く") { CXCallDirectoryManager.sharedInstance.openSettings { _ in } }
                    Button("電話帳登録番号を同期して保護") { store.syncContactsForProtection() }
                    Text("電話帳の番号を端末内で比較し、ブラックリストから除外します。連絡先へのアクセスを許可してください。同期済み \(store.protectedContactsCount) 件")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("メールとプライバシー") {
                    Text("メール本文・送信元・電話番号は外部サーバーへ送信しません。ウェブ検索を選んだ場合、番号は検索サービスに送信されます。")
                    Text("このアプリはiOSのメール受信箱、連絡先、通話履歴を読み取りません。")
                }
                Section("auメール") { Text("auメールを開いて対象メールをコピーし、メール検査画面へ貼り付けてください。IMAPアカウントの自動接続は未実装です。") }
            }.navigationTitle("設定")
        }
    }
}
