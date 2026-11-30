import Foundation
import Postbox
import SwiftSignalKit

/// PHANTOM: adds a short service line to Saved Messages after a market purchase done inside the app. It is a local line only:
/// it is not sent anywhere and it is not a real gift message.
public func phantomAddSavedPurchaseNote(account: Account, title: String, price: Int64, isTon: Bool) -> Signal<Never, NoError> {
    return account.postbox.transaction { transaction -> Void in
        let peerId = account.peerId
        let timestamp = Int32(account.network.context.globalTime())
        let randomId = Int64.random(in: Int64.min ... Int64.max)
        let amount: String
        if isTon {
            amount = String(format: "%.2f", Double(price) / 1_000_000_000.0) + " TON"
        } else {
            amount = "\(price) ★"
        }
        let text = "Вы купили \(title) за \(amount)"
        let message = StoreMessage(peerId: peerId, namespace: Namespaces.Message.Local, customStableId: nil, globallyUniqueId: randomId, groupingKey: nil, threadId: nil, timestamp: timestamp, flags: [], tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: peerId, text: "", attributes: [], media: [
            TelegramMediaAction(action: .customText(text: text, entities: [], additionalAttributes: nil))
        ])
        let _ = transaction.addMessages([message], location: .Random)
    }
    |> ignoreValues
}
