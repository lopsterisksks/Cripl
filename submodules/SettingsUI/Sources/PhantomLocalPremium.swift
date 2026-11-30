import Foundation
import TelegramCore

/// Local Premium switch. It only turns Premium-looking features on inside this app (the app's own idea of "isPremium");
/// the Telegram server still decides what a real Premium account can do, so server-side features keep working only with real Premium.
public enum PhantomLocalPremium {
    private static let key = "phantom.localPremium"

    public static var isOn: Bool {
        get { return UserDefaults.standard.bool(forKey: key) }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            PhantomStore.shared.notifyChanged()
        }
    }
}
