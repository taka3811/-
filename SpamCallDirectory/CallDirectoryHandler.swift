import CallKit
import Foundation

final class CallDirectoryHandler: CXCallDirectoryProvider {
    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        let shared = UserDefaults(suiteName: "group.jp.local.spamchecker")
        guard shared?.bool(forKey: "autoBlock") == true,
              let numbers = shared?.stringArray(forKey: "blacklist") else {
            context.completeRequest(); return
        }
        let protected = Set(shared?.stringArray(forKey: "protectedContacts") ?? [])
        let sorted = numbers.filter { !protected.contains($0) }.compactMap(UInt64.init).sorted()
        for number in sorted { context.addBlockingEntry(withNextSequentialPhoneNumber: number) }
        context.completeRequest()
    }
}
