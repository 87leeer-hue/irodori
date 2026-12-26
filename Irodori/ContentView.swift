import UIKit
import SwiftUI

struct ContentView: View {
    var body: some View {
        LocalWebView()
            .background(LaunchBackground.color)
            .ignoresSafeArea()
    }
}

enum LaunchBackground {
    /// Matches irodori.html: dark #0c0d10, light #f6f6f4.
    static let color = Color(UIColor { traits in
        if traits.userInterfaceStyle == .light {
            return UIColor(red: 0xF6 / 255, green: 0xF6 / 255, blue: 0xF4 / 255, alpha: 1)
        }
        return UIColor(red: 0x0C / 255, green: 0x0D / 255, blue: 0x10 / 255, alpha: 1)
    })

    static func uiColor(for traits: UITraitCollection) -> UIColor {
        if traits.userInterfaceStyle == .light {
            return UIColor(red: 0xF6 / 255, green: 0xF6 / 255, blue: 0xF4 / 255, alpha: 1)
        }
        return UIColor(red: 0x0C / 255, green: 0x0D / 255, blue: 0x10 / 255, alpha: 1)
    }
}
