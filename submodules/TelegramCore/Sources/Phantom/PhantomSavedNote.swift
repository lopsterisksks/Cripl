import Foundation
import Postbox
import SwiftSignalKit

/// PHANTOM: adds a short service line to Saved Messages after a market purchase done inside the app. It is a local line only:
/// it is not sent anywhere and it is not a real gift message.
public func phantomAddSavedPurchaseNote(account: Account, title: String, price: Int64, isTon: Bool, gift: StarGift.UniqueGift? = nil) -> Signal<Never, NoError> {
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
        let action: TelegramMediaActionType
        var flags: StoreMessageFlags = []
        if let gift {
            // A real gift service message (the gift picture and the "owner" look), not a plain text line.
            let owned = gift.withResellAmounts(nil).withOwner(.peerId(peerId))
            action = .starGiftUnique(gift: .unique(owned), isUpgrade: false, isTransferred: false, savedToProfile: true, canExportDate: nil, transferStars: nil, isRefunded: false, isPrepaidUpgrade: false, peerId: peerId, senderId: peerId, savedId: nil, resaleAmount: CurrencyAmount(amount: StarsAmount(value: price, nanos: 0), currency: isTon ? .ton : .stars), canTransferDate: nil, canResaleDate: nil, dropOriginalDetailsStars: nil, assigned: false, fromOffer: false, canCraftAt: nil, isCrafted: false, text: nil, entities: nil, nameHidden: false)
            flags = [.Incoming]
        } else {
            action = .customText(text: text, entities: [], additionalAttributes: nil)
        }
        let message = StoreMessage(peerId: peerId, namespace: Namespaces.Message.Local, customStableId: nil, globallyUniqueId: randomId, groupingKey: nil, threadId: nil, timestamp: timestamp, flags: flags, tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: peerId, text: "", attributes: [], media: [
            TelegramMediaAction(action: action)
        ])
        let _ = transaction.addMessages([message], location: .Random)
    }
    |> ignoreValues
}

/// PHANTOM: puts a real-looking outgoing gift message into the chat with the recipient after a gift "sent" inside the app.
/// Local only: nothing is sent to Telegram, the other person does not receive anything.
public func phantomAddOutgoingGiftMessage(account: Account, toPeerId: PeerId, gift: StarGift.Gift, text: String?, entities: [MessageTextEntity]?, hideName: Bool) -> Signal<Never, NoError> {
    return account.postbox.transaction { transaction -> Void in
        let timestamp = Int32(account.network.context.globalTime())
        let randomId = Int64.random(in: Int64.min ... Int64.max)
        let action: TelegramMediaActionType = .starGift(gift: .generic(gift), convertStars: nil, text: text, entities: entities, nameHidden: hideName, savedToProfile: false, converted: false, upgraded: false, canUpgrade: false, upgradeStars: nil, isRefunded: false, isPrepaidUpgrade: false, upgradeMessageId: nil, peerId: toPeerId, senderId: account.peerId, savedId: nil, prepaidUpgradeHash: nil, giftMessageId: nil, upgradeSeparate: false, isAuctionAcquired: false, toPeerId: toPeerId, number: nil)
        let message = StoreMessage(peerId: toPeerId, namespace: Namespaces.Message.Local, customStableId: nil, globallyUniqueId: randomId, groupingKey: nil, threadId: nil, timestamp: timestamp, flags: [], tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: account.peerId, text: "", attributes: [], media: [
            TelegramMediaAction(action: action)
        ])
        let _ = transaction.addMessages([message], location: .Random)
    }
    |> ignoreValues
}

/// PHANTOM: an NFT gift "sent" to another person: a real-looking outgoing NFT gift message in the chat with them. Local only.
public func phantomAddOutgoingUniqueGiftMessage(account: Account, toPeerId: PeerId, gift: StarGift.UniqueGift) -> Signal<Never, NoError> {
    return account.postbox.transaction { transaction -> Void in
        let timestamp = Int32(account.network.context.globalTime())
        let randomId = Int64.random(in: Int64.min ... Int64.max)
        let given = gift.withResellAmounts(nil).withOwner(.peerId(toPeerId))
        let action: TelegramMediaActionType = .starGiftUnique(gift: .unique(given), isUpgrade: false, isTransferred: true, savedToProfile: false, canExportDate: nil, transferStars: nil, isRefunded: false, isPrepaidUpgrade: false, peerId: toPeerId, senderId: account.peerId, savedId: nil, resaleAmount: nil, canTransferDate: nil, canResaleDate: nil, dropOriginalDetailsStars: nil, assigned: true, fromOffer: false, canCraftAt: nil, isCrafted: false, text: nil, entities: nil, nameHidden: false)
        let message = StoreMessage(peerId: toPeerId, namespace: Namespaces.Message.Local, customStableId: nil, globallyUniqueId: randomId, groupingKey: nil, threadId: nil, timestamp: timestamp, flags: [], tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: account.peerId, text: "", attributes: [], media: [
            TelegramMediaAction(action: action)
        ])
        let _ = transaction.addMessages([message], location: .Random)
    }
    |> ignoreValues
}
