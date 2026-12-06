import Foundation
import SwiftUI

final class AppSettings: ObservableObject {
    private enum Keys {
        static let startURL = "cbt_start_url"
        static let userAgent = "cbt_user_agent"
        static let antiBlurEnabled = "cbt_anti_blur_enabled"
        static let bubbleOpacity = "cbt_bubble_opacity"
    }

    static let defaultStartURL = "http://cbt.dp2jkt.com"
    static let defaultUserAgent = "dp2jktsukses"

    @Published var startURL: String {
        didSet { UserDefaults.standard.set(startURL, forKey: Keys.startURL) }
    }

    @Published var userAgent: String {
        didSet { UserDefaults.standard.set(userAgent, forKey: Keys.userAgent) }
    }

    @Published var antiBlurEnabled: Bool {
        didSet { UserDefaults.standard.set(antiBlurEnabled, forKey: Keys.antiBlurEnabled) }
    }

    @Published var bubbleOpacity: Double {
        didSet { UserDefaults.standard.set(bubbleOpacity, forKey: Keys.bubbleOpacity) }
    }

    init() {
        let defaults = UserDefaults.standard
        self.startURL = defaults.string(forKey: Keys.startURL) ?? Self.defaultStartURL
        self.userAgent = defaults.string(forKey: Keys.userAgent) ?? Self.defaultUserAgent
        if defaults.object(forKey: Keys.antiBlurEnabled) == nil {
            self.antiBlurEnabled = true
        } else {
            self.antiBlurEnabled = defaults.bool(forKey: Keys.antiBlurEnabled)
        }
        if defaults.object(forKey: Keys.bubbleOpacity) == nil {
            self.bubbleOpacity = 0.15
        } else {
            self.bubbleOpacity = defaults.double(forKey: Keys.bubbleOpacity)
        }
    }

    func resetDefaults() {
        startURL = Self.defaultStartURL
        userAgent = Self.defaultUserAgent
        antiBlurEnabled = true
        bubbleOpacity = 0.15
    }
}
