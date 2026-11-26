import Foundation
import CallKit
import Combine
import UserNotifications
import Contacts

enum Risk: String, Codable, CaseIterable {
    case high = "高", medium = "中", low = "低"
}

struct CheckRecord: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var kind: String
    var title: String
    var risk: Risk
    var details: [String]
}

enum LocalChecker {
    static func inspect(sender: String, body: String) -> (Risk, [String]) {
        let text = (sender + "\n" + body).lowercased()
        var score = 0
        var reasons: [String] = []
        let urgent = ["至急", "緊急", "アカウント停止", "利用停止", "本日中", "凍結", "未払い", "本人確認"]
        let credentials = ["パスワード", "暗証番号", "認証コード", "クレジットカード", "口座情報", "ログインしてください"]
        let money = ["振込", "送金", "電子マネー", "ギフトカード", "未納料金", "違約金"]
        if urgent.contains(where: text.contains) { score += 2; reasons.append("急がせる表現が含まれています") }
        if credentials.contains(where: text.contains) { score += 3; reasons.append("認証情報や金融情報を求める表現があります") }
        if money.contains(where: text.contains) { score += 2; reasons.append("送金・支払いを求める表現があります") }
        let urls = extractURLs(body)
        if urls.contains(where: { url in
            guard let host = URLComponents(string: url)?.host?.lowercased() else { return true }
            return host.contains("xn--") || host.split(separator: ".").count >= 5 || host.contains("secure-") || host.contains("login-")
        }) { score += 3; reasons.append("URLのホスト名に偽装の可能性があります") }
        if urls.contains(where: { $0.lowercased().hasPrefix("http://") }) { score += 2; reasons.append("暗号化されていないHTTPリンクがあります") }
        if let host = sender.split(separator: "@").last?.lowercased(), ["gmail.com", "yahoo.co.jp", "outlook.com"].contains(String(host)), text.contains("銀行") || text.contains("カード") || text.contains("au") {
            score += 1; reasons.append("表示内容と送信元ドメインの関係を確認してください")
        }
        if reasons.isEmpty { reasons.append("既知の危険パターンは見つかりませんでした。安全を保証するものではありません") }
        return (score >= 5 ? .high : score >= 2 ? .medium : .low, reasons)
    }

    static func extractURLs(_ text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"https?://[^\s<>\"』」]+"#, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text).map { String(text[$0]).trimmingCharacters(in: .punctuationCharacters) } }
    }

    static func normalizedPhone(_ input: String) -> String {
        let digits = input.filter(\.isNumber)
        if digits.hasPrefix("81") { return digits }
        if digits.hasPrefix("0") { return "81" + String(digits.dropFirst()) }
        return digits
    }
}

@MainActor final class AppStore: ObservableObject {
    @Published var records: [CheckRecord] = []
    @Published var blacklist: [String] = []
    @Published var protectedContactsCount = 0
    @Published var autoBlock = false { didSet { UserDefaults.standard.set(autoBlock, forKey: "autoBlock"); group?.set(autoBlock, forKey: "autoBlock"); syncCallDirectory() } }
    private let group = UserDefaults(suiteName: "group.jp.local.spamchecker")

    init() {
        records = (try? JSONDecoder().decode([CheckRecord].self, from: UserDefaults.standard.data(forKey: "records") ?? Data())) ?? []
        blacklist = group?.stringArray(forKey: "blacklist") ?? []
        protectedContactsCount = group?.stringArray(forKey: "protectedContacts")?.count ?? 0
        autoBlock = UserDefaults.standard.bool(forKey: "autoBlock")
    }

    func add(_ record: CheckRecord) {
        records.insert(record, at: 0)
        records = Array(records.prefix(500))
        if let data = try? JSONEncoder().encode(records) { UserDefaults.standard.set(data, forKey: "records") }
    }

    func addToBlacklist(_ input: String) {
        let number = LocalChecker.normalizedPhone(input)
        guard number.count >= 8, !blacklist.contains(number) else { return }
        blacklist.append(number)
        group?.set(blacklist, forKey: "blacklist")
        syncCallDirectory()
    }

    func removeFromBlacklist(_ number: String) {
        blacklist.removeAll { $0 == number }
        group?.set(blacklist, forKey: "blacklist")
        syncCallDirectory()
    }

    func syncContactsForProtection() {
        let contactStore = CNContactStore()
        contactStore.requestAccess(for: .contacts) { [weak self] granted, _ in
            guard granted, let self else { return }
            let request = CNContactFetchRequest(keysToFetch: [CNContactPhoneNumbersKey as CNKeyDescriptor])
            var protected = Set<String>()
            do {
                try contactStore.enumerateContacts(with: request) { contact, _ in
                    for phone in contact.phoneNumbers {
                        let number = LocalChecker.normalizedPhone(phone.value.stringValue)
                        if number.count >= 8 { protected.insert(number) }
                    }
                }
            } catch { return }
            DispatchQueue.main.async {
                self.group?.set(Array(protected).sorted(), forKey: "protectedContacts")
                self.protectedContactsCount = protected.count
                self.syncCallDirectory()
            }
        }
    }

    func notifyDanger(_ title: String) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent(); content.title = "迷惑メールの可能性"; content.body = title
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    private func syncCallDirectory() {
        CXCallDirectoryManager.sharedInstance.reloadExtension(withIdentifier: "jp.local.spamchecker.call-directory") { _, _ in }
    }
}
