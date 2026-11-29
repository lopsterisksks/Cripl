import Foundation
import UIKit
import Display
import TelegramPresentationData
import PresentationDataUtils
import AccountContext

/// One-time greeting the first time the app is opened with PHANTOM inside.
public func phantomShowWelcomeIfNeeded(context: AccountContext) {
    let flag = "phantom.welcome.shown"
    if UserDefaults.standard.bool(forKey: flag) {
        return
    }
    guard let window = context.sharedContext.mainWindow else {
        return
    }
    UserDefaults.standard.set(true, forKey: flag)
    let alert = textAlertController(
        context: context,
        title: "Добро пожаловать в PHANTOM",
        text: "Спасибо, что скачали! Откройте Настройки → PHANTOM и введите ключ доступа, чтобы включить оформление.",
        actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]
    )
    window.present(alert, on: .root)
}
