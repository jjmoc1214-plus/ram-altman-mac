import Foundation
import SwiftUI

@MainActor
final class SettingsStore: ObservableObject {
    @AppStorage("recipient") var recipient: String = ""
    @AppStorage("sender") var sender: String = ""
    @AppStorage("fromName") var fromName: String = ""
    @AppStorage("threshold") var threshold: Int = 10
    @AppStorage("dailyEnabled") var dailyEnabled: Bool = false

    var isConfigured: Bool {
        !recipient.isEmpty && !sender.isEmpty
    }
}
