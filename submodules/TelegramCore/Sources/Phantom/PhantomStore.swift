import Foundation
import UIKit
import SwiftSignalKit

/// PHANTOM: local cosmetics only. Nothing here is sent to Telegram or to other people; it changes how YOUR app looks.
public struct PhantomGift: Codable, Equatable {
    public var id: String
    public var title: String
    public var symbol: String
    public var rarity: String
    public var price: Int
    public var isPinned: Bool
    public var isWorn: Bool
    /// Set for gifts added by link / slug (local visual only); nil for catalog gifts, so older saved data still decodes.
    public var link: String? = nil
    /// When the gift was added to the PHANTOM inventory (nil for gifts saved by older versions).
    public var added: Date? = nil
}

/// One sticker on the GRAM card. x / y are 0...1 inside the card; everything is local.
public struct PhantomSticker: Codable, Equatable {
    public var id: String
    public var gift: String
    public var x: Double
    public var y: Double
    public var scale: Double
    public var rotation: Double
    public init(id: String, gift: String, x: Double, y: Double, scale: Double, rotation: Double) {
        self.id = id; self.gift = gift; self.x = x; self.y = y; self.scale = scale; self.rotation = rotation
    }
}

public struct PhantomCardState: Codable, Equatable {
    public var background: Int
    public var stickers: [PhantomSticker]
    public init(background: Int = 0, stickers: [PhantomSticker] = []) {
        self.background = background; self.stickers = stickers
    }
}

public struct PhantomTransaction: Codable, Equatable {
    public var id: String
    public var title: String
    public var amount: Int
    public var date: Date
    /// Set for TON records (the TON change); nil for Stars records, so older saved history still decodes.
    public var tonDelta: Double? = nil
}

public final class PhantomStore {
    public static let shared = PhantomStore()

    public enum Key: String {
        case theme = "phantom.theme"
        case frame = "phantom.frame"
        case badge = "phantom.badge"
        case glow = "phantom.glow"
        case vinylSpin = "phantom.vinylSpin"
        case soundCloudURL = "phantom.soundCloudURL"
        case ownName = "phantom.own.name"
        case ownBio = "phantom.own.bio"
        case ownStatus = "phantom.own.status"
        case ownNumber = "phantom.own.number"
        case ownUsername = "phantom.own.username"
        case ownChannel = "phantom.own.channel"   // @username of the channel shown in the own profile (local)
        case nicknames = "phantom.nicknames"      // [String(peerId): String]
        case notes = "phantom.notes"              // [String(peerId): String]
        case starsBalance = "phantom.visual.stars"
        case tonBalance = "phantom.visual.ton"
        case gifts = "phantom.visual.gifts"
        case transactions = "phantom.visual.transactions"
        case peerCosmetics = "phantom.peer.cosmetics"
        case card = "phantom.visual.card"
    }

    private init() {
        UserDefaults.standard.removeObject(forKey: "phantom.unlockedUntil")   // old versions stored the unlock here
    }

    public static let didChangeNotification = Notification.Name("PhantomStore_didChangeNotification")
    private let defaults = UserDefaults.standard
    private var revision: Int = 0
    private let stateLock = NSLock()
    private let economyLock = NSLock()
    private var unlockedUntilValue: TimeInterval = 0
    private let promise = ValuePromise<Int>(0, ignoreRepeated: false)
    public var changes: Signal<Int, NoError> { return self.promise.get() }

    // MARK: limits (same idea as the schema in Tweak.xm)
    private static let limits: [Key: Int] = [
        .theme: 32, .frame: 32, .badge: 32, .soundCloudURL: 300,
        .ownName: 64, .ownBio: 200, .ownStatus: 64, .ownNumber: 32, .ownUsername: 32, .ownChannel: 40
    ]

    public static func limit(for key: Key) -> Int? { return PhantomStore.limits[key] }

    public func string(_ key: Key, default value: String = "") -> String {
        return self.defaults.string(forKey: key.rawValue) ?? value
    }

    public func set(_ key: Key, _ value: String) {
        var value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let limit = PhantomStore.limits[key], value.count > limit {
            value = String(value.prefix(limit))
        }
        if key == .soundCloudURL, !value.isEmpty, !PhantomStore.isSoundCloudURL(value) {
            return
        }
        self.defaults.set(value, forKey: key.rawValue)
        self.bump()
    }

    public func bool(_ key: Key, default value: Bool = false) -> Bool {
        if self.defaults.object(forKey: key.rawValue) == nil { return value }
        return self.defaults.bool(forKey: key.rawValue)
    }

    public func set(_ key: Key, _ value: Bool) {
        self.defaults.set(value, forKey: key.rawValue)
        self.bump()
    }

    // MARK: local names / notes for other people (like renaming a contact). Visual username / number / badge for other people live in `peerCosmetics` below; they only change what THIS device draws.
    public func nickname(peerId: Int64) -> String? {
        let map = self.defaults.dictionary(forKey: Key.nicknames.rawValue) as? [String: String]
        let value = map?[String(peerId)]
        return (value?.isEmpty ?? true) ? nil : value
    }

    public func setNickname(peerId: Int64, _ value: String?) {
        self.updateMap(.nicknames, peerId: peerId, value: value, limit: 64)
    }

    public func note(peerId: Int64) -> String? {
        let map = self.defaults.dictionary(forKey: Key.notes.rawValue) as? [String: String]
        let value = map?[String(peerId)]
        return (value?.isEmpty ?? true) ? nil : value
    }

    public func setNote(peerId: Int64, _ value: String?) {
        self.updateMap(.notes, peerId: peerId, value: value, limit: 300)
    }

    private func updateMap(_ key: Key, peerId: Int64, value: String?, limit: Int) {
        var map = (self.defaults.dictionary(forKey: key.rawValue) as? [String: String]) ?? [:]
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            map[String(peerId)] = nil
        } else {
            map[String(peerId)] = String(trimmed.prefix(limit))
        }
        self.defaults.set(map, forKey: key.rawValue)
        self.bump()
    }

    // MARK: - PHANTOM-only visual economy. No Telegram payment API is called.
    public var visualStarsBalance: Int {
        get { return self.defaults.object(forKey: Key.starsBalance.rawValue) as? Int ?? 2500 }
        set { self.defaults.set(max(0, newValue), forKey: Key.starsBalance.rawValue); self.bump() }
    }

    public var visualTonBalance: Double {
        get { return self.defaults.object(forKey: Key.tonBalance.rawValue) as? Double ?? 12.5 }
        set { self.defaults.set(max(0.0, newValue), forKey: Key.tonBalance.rawValue); self.bump() }
    }

    public var visualGifts: [PhantomGift] {
        get {
            guard let data = self.defaults.data(forKey: Key.gifts.rawValue),
                  let values = try? JSONDecoder().decode([PhantomGift].self, from: data) else { return [] }
            // Only real NFTs (added by link or bought on the market); the old built-in drawn gifts are gone.
            return values.filter { $0.id.hasPrefix("nft:") }
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { self.defaults.set(data, forKey: Key.gifts.rawValue) }
            self.bump()
        }
    }

    public var visualTransactions: [PhantomTransaction] {
        get {
            guard let data = self.defaults.data(forKey: Key.transactions.rawValue),
                  let values = try? JSONDecoder().decode([PhantomTransaction].self, from: data) else { return [] }
            return values.sorted { $0.date > $1.date }
        }
        set {
            if let data = try? JSONEncoder().encode(Array(newValue.prefix(100))) { self.defaults.set(data, forKey: Key.transactions.rawValue) }
            self.bump()
        }
    }

    private func appendTransaction(_ transaction: PhantomTransaction) {
        var history = self.visualTransactions
        history.insert(transaction, at: 0)
        if let data = try? JSONEncoder().encode(Array(history.prefix(100))) { self.defaults.set(data, forKey: Key.transactions.rawValue) }
    }

    private static func localized(ru: String, en: String) -> String {
        return (Locale.preferredLanguages.first?.hasPrefix("ru") ?? false) ? ru : en
    }

    @discardableResult
    public func purchaseVisualGift(id: String) -> Bool {
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        guard let item = PhantomStore.visualGiftCatalog.first(where: { $0.id == id }),
              !self.visualGifts.contains(where: { $0.id == id }),
              self.visualGifts.count < PhantomStore.visualGiftLimit,
              self.visualStarsBalance >= item.price else { return false }
        self.defaults.set(self.visualStarsBalance - item.price, forKey: Key.starsBalance.rawValue)
        var gifts = self.visualGifts
        var bought = item
        bought.added = Date()
        gifts.append(bought)
        if let data = try? JSONEncoder().encode(gifts) { self.defaults.set(data, forKey: Key.gifts.rawValue) }
        self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: PhantomStore.localized(ru: "Покупка · ", en: "Purchase · ") + item.title, amount: -item.price, date: Date()))
        self.bump()
        return true
    }

    /// Sets the Stars number that is drawn inside PHANTOM only. Logged in the local history.
    public func setVisualStars(_ value: Int) {
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        let old = self.visualStarsBalance
        let new = max(0, min(value, 1_000_000_000))
        guard new != old else { return }
        self.defaults.set(new, forKey: Key.starsBalance.rawValue)
        self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: PhantomStore.localized(ru: "Баланс · Stars", en: "Balance · Stars"), amount: new - old, date: Date()))
        self.bump()
    }

    /// Sets the GRAM number (stored under the old TON key) that is drawn inside PHANTOM only. Logged in the local history.
    public func setVisualTon(_ value: Double, title: String? = nil) {
        guard value.isFinite else { return }
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        let old = self.visualTonBalance
        let new = (max(0.0, min(value, 1_000_000_000.0)) * 100.0).rounded() / 100.0
        guard new != old else { return }
        self.defaults.set(new, forKey: Key.tonBalance.rawValue)
        self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: title ?? PhantomStore.localized(ru: "Баланс · GRAM", en: "Balance · GRAM"), amount: 0, date: Date(), tonDelta: new - old))
        self.bump()
    }

    /// Adds (or subtracts) Stars as a local operation and writes it to the history. Drawn inside PHANTOM only.
    public func addVisualOperation(delta: Int, title: String? = nil) {
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        let old = self.visualStarsBalance
        let new = max(0, min(old + delta, 1_000_000_000))
        guard new != old else { return }
        self.defaults.set(new, forKey: Key.starsBalance.rawValue)
        self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: title ?? PhantomStore.localized(ru: "Операция · Stars", en: "Operation · Stars"), amount: new - old, date: Date()))
        self.bump()
    }

    public static let visualGiftLimit = 100   // the gifts page has room for 100 owned gifts (manage rows 300 ..< 500)

    /// "https://t.me/nft/PlushPepe-49", "t.me/nft/PlushPepe-49" or just "PlushPepe-49" -> "PlushPepe-49". Anything else -> nil.
    public static func nftSlug(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r,;<>()\"'"))
        if let cut = text.firstIndex(where: { $0 == "?" || $0 == "#" }) { text = String(text[text.startIndex ..< cut]) }
        while text.hasSuffix("/") { text.removeLast() }
        guard let last = text.split(separator: "/").last.map(String.init) else { return nil }
        let parts = last.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, let number = Int(parts[1]), number > 0, number < 1_000_000_000 else { return nil }
        let name = parts[0]
        guard name.count >= 2, name.count <= 40,
              name.unicodeScalars.allSatisfy({ $0.isASCII && CharacterSet.alphanumerics.contains($0) }) else { return nil }
        return name + "-" + String(number)
    }

    private static func fnv(_ text: String) -> UInt32 {
        var h: UInt32 = 2166136261
        for b in text.lowercased().utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        return h
    }

    /// "PlushPepe", 49 -> "Plush Pepe #49".
    private static func nftTitle(name: String, number: Int) -> String {
        var out = ""
        var previous: Character?
        for ch in name {
            if let p = previous, ch.isUppercase, p.isLowercase || p.isNumber { out.append(" ") }
            out.append(ch)
            previous = ch
        }
        return out + " #" + String(number)
    }

    private static let nftSymbols = ["gift.fill", "heart.fill", "bolt.fill", "leaf.fill", "star.fill", "pawprint.fill", "snowflake", "drop.fill", "cube.fill", "bell.fill", "eye.fill", "trophy.fill"]

    /// Adds local NFT-style gifts from links or slugs separated by spaces, commas or new lines. Returns how many were added.
    /// Nothing is sent to Telegram and no ownership is created: the gift is only drawn inside PHANTOM.
    @discardableResult
    public func addVisualNFTs(_ text: String) -> Int {
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        var gifts = self.visualGifts
        var added: [String] = []
        for token in text.components(separatedBy: CharacterSet(charactersIn: " \t\n\r,;")) where !token.isEmpty {
            guard gifts.count < PhantomStore.visualGiftLimit, let slug = PhantomStore.nftSlug(from: token) else { continue }
            let id = "nft:" + slug.lowercased()
            if gifts.contains(where: { $0.id == id }) { continue }
            let parts = slug.split(separator: "-").map(String.init)
            let title = PhantomStore.nftTitle(name: parts[0], number: Int(parts[1]) ?? 0)
            let symbol = PhantomStore.nftSymbols[Int(PhantomStore.fnv(parts[0]) % UInt32(PhantomStore.nftSymbols.count))]
            let rarity = ["Common", "Rare", "Epic", "Legendary"][Int(PhantomStore.fnv(slug) % 4)]
            gifts.append(PhantomGift(id: id, title: title, symbol: symbol, rarity: rarity, price: 0, isPinned: false, isWorn: false, link: "https://t.me/nft/" + slug, added: Date()))
            added.append(title)
        }
        guard !added.isEmpty else { return 0 }
        if let data = try? JSONEncoder().encode(gifts) { self.defaults.set(data, forKey: Key.gifts.rawValue) }
        let label = added.count == 1 ? added[0] : String(added.count)
        self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: PhantomStore.localized(ru: "NFT добавлен · ", en: "NFT added · ") + label, amount: 0, date: Date()))
        self.bump()
        return added.count
    }

    // Market NFTs kept as full gift objects so the profile Gifts tab can draw them like real gifts.
    private static let marketKey = "phantom.market.gifts"

    public struct MarketGift: Codable {
        public var slug: String
        public var data: Data
        public var pinned: Bool
        public var date: Int32
    }

    public var marketGifts: [MarketGift] {
        guard let data = self.defaults.data(forKey: PhantomStore.marketKey),
              let value = try? JSONDecoder().decode([MarketGift].self, from: data) else { return [] }
        return value
    }

    public func storeMarketGift(_ gift: StarGift.UniqueGift) {
        guard let data = try? JSONEncoder().encode(gift) else { return }
        var list = self.marketGifts
        guard !list.contains(where: { $0.slug == gift.slug }) else { return }
        list.append(MarketGift(slug: gift.slug, data: data, pinned: false, date: Int32(Date().timeIntervalSince1970)))
        if let encoded = try? JSONEncoder().encode(list) { self.defaults.set(encoded, forKey: PhantomStore.marketKey) }
        self.bump()
    }

    public func setMarketGiftPinned(slug: String, pinned: Bool) {
        var list = self.marketGifts
        guard let index = list.firstIndex(where: { $0.slug == slug }) else { return }
        list[index].pinned = pinned
        if let encoded = try? JSONEncoder().encode(list) { self.defaults.set(encoded, forKey: PhantomStore.marketKey) }
        self.bump()
    }

    /// Slug of the market NFT that is "worn" (local, visual only). nil when none.
    public var wornMarketSlug: String? {
        get { return self.defaults.string(forKey: "phantom.market.worn") }
        set {
            if let newValue { self.defaults.set(newValue, forKey: "phantom.market.worn"); self.defaults.removeObject(forKey: "phantom.local.emoji.file") } else { self.defaults.removeObject(forKey: "phantom.market.worn") }
            self.bump()
        }
    }

    /// The worn NFT as the profile status of the own account (the real NFT picture, not a symbol). Local, visual only.
    public func localWornEmojiStatus(userId: Int64) -> PeerEmojiStatus? {
        guard self.isUnlocked, self.ownPeerIdRaw != 0, self.ownPeerIdRaw == userId, let slug = self.wornMarketSlug,
              let entry = self.marketGifts.first(where: { $0.slug == slug }),
              let unique = try? JSONDecoder().decode(StarGift.UniqueGift.self, from: entry.data) else { return nil }
        var file: TelegramMediaFile?
        var patternFile: TelegramMediaFile?
        var innerColor: Int32?
        var outerColor: Int32?
        var patternColor: Int32?
        var textColor: Int32?
        for attribute in unique.attributes {
            switch attribute {
            case let .model(_, fileValue, _, _):
                file = fileValue
            case let .pattern(_, patternFileValue, _):
                patternFile = patternFileValue
            case let .backdrop(_, _, innerColorValue, outerColorValue, patternColorValue, textColorValue, _):
                innerColor = innerColorValue
                outerColor = outerColorValue
                patternColor = patternColorValue
                textColor = textColorValue
            default:
                break
            }
        }
        guard let file, let patternFile, let innerColor, let outerColor, let patternColor, let textColor else { return nil }
        return PeerEmojiStatus(content: .starGift(id: unique.id, fileId: file.fileId.id, title: unique.title, slug: unique.slug, patternFileId: patternFile.fileId.id, innerColor: innerColor, outerColor: outerColor, patternColor: patternColor, textColor: textColor), expirationDate: nil)
    }

    /// Peer id (raw) of the public channel that is shown in the own profile as the personal channel. 0 = none. Local only.
    public var localChannelPeerIdRaw: Int64 {
        get { return (self.defaults.object(forKey: "phantom.own.channel.id") as? NSNumber)?.int64Value ?? 0 }
        set {
            if newValue == 0 { self.defaults.removeObject(forKey: "phantom.own.channel.id") } else { self.defaults.set(newValue, forKey: "phantom.own.channel.id") }
            self.bump()
        }
    }

    /// A regular (non-NFT) emoji status of the own account, kept locally so that it stays after the server refuses or reverts it.
    public func setLocalEmojiStatus(fileId: Int64?, expirationDate: Int32?) {
        if let fileId {
            self.defaults.set(fileId, forKey: "phantom.local.emoji.file")
            if let expirationDate { self.defaults.set(Int(expirationDate), forKey: "phantom.local.emoji.until") } else { self.defaults.removeObject(forKey: "phantom.local.emoji.until") }
            self.defaults.removeObject(forKey: "phantom.market.worn")
        } else {
            self.defaults.removeObject(forKey: "phantom.local.emoji.file")
            self.defaults.removeObject(forKey: "phantom.local.emoji.until")
        }
        self.bump()
    }

    public func localPlainEmojiStatus(userId: Int64) -> PeerEmojiStatus? {
        guard self.isUnlocked, self.ownPeerIdRaw != 0, self.ownPeerIdRaw == userId,
              let number = self.defaults.object(forKey: "phantom.local.emoji.file") as? NSNumber else { return nil }
        var until: Int32?
        if let value = self.defaults.object(forKey: "phantom.local.emoji.until") as? Int {
            if Int(Date().timeIntervalSince1970) >= value { return nil }
            until = Int32(clamping: value)
        }
        return PeerEmojiStatus(content: .emoji(fileId: number.int64Value), expirationDate: until)
    }

    /// Local resale price of an owned NFT (visual only). nil when not for sale.
    public func marketGiftResale(slug: String) -> CurrencyAmount? {
        guard let all = self.defaults.dictionary(forKey: "phantom.market.resale") as? [String: [String: Int64]], let entry = all[slug] else { return nil }
        if let stars = entry["stars"] {
            return CurrencyAmount(amount: StarsAmount(value: stars, nanos: 0), currency: .stars)
        } else if let ton = entry["ton"] {
            return CurrencyAmount(amount: StarsAmount(value: ton, nanos: 0), currency: .ton)
        }
        return nil
    }

    public func setMarketGiftResale(slug: String, price: CurrencyAmount?) {
        var all = (self.defaults.dictionary(forKey: "phantom.market.resale") as? [String: [String: Int64]]) ?? [:]
        if let price {
            all[slug] = [price.currency == .ton ? "ton" : "stars": price.amount.value]
        } else {
            all.removeValue(forKey: slug)
        }
        self.defaults.set(all, forKey: "phantom.market.resale")
        self.bump()
    }

    /// Success chance (percent) of the local craft for a number of gifts. Fewer than two gifts cannot be crafted.
    public static func craftChance(count: Int) -> Int {
        switch count {
        case ..<2: return 0
        case 2: return 35
        case 3: return 60
        default: return 85
        }
    }

    public enum CraftResult {
        case success(StarGift.UniqueGift)
        case failed
    }

    /// Local craft: the chosen gifts leave the inventory; on success one new gift with mixed traits appears. Nothing is sent anywhere.
    public func craftMarketGifts(slugs: [String]) -> CraftResult? {
        let unique = Array(Set(slugs))
        guard unique.count >= 2, unique.count <= 4 else { return nil }
        let owned = self.marketGifts
        var donors: [StarGift.UniqueGift] = []
        for slug in unique {
            guard let entry = owned.first(where: { $0.slug == slug }), let gift = try? JSONDecoder().decode(StarGift.UniqueGift.self, from: entry.data) else { return nil }
            donors.append(gift)
        }
        let roll = Int.random(in: 1...100)
        for slug in unique { self.removeMarketGift(slug: slug) }
        guard roll <= PhantomStore.craftChance(count: unique.count), let base = donors.randomElement() else { return .failed }
        let number = Int32.random(in: 1000...max(1001, base.availability.total))
        let compact = base.title.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "'", with: "")
        let crafted = base.phantomCrafted(donors: donors, id: Int64.random(in: 1...Int64.max), number: number, slug: "\(compact)-\(number)")
        self.storeMarketGift(crafted)
        return .success(crafted)
    }

    public func removeMarketGift(slug: String) {
        let list = self.marketGifts.filter { $0.slug != slug }
        if self.wornMarketSlug == slug { self.defaults.removeObject(forKey: "phantom.market.worn") }
        if let encoded = try? JSONEncoder().encode(list) { self.defaults.set(encoded, forKey: PhantomStore.marketKey) }
        self.bump()
    }

    /// The GRAM wallet card of the own profile, built from the local TON balance (no stickers). Local only.
    public func localWalletCard() -> WalletCard? {
        let balance = Int64((self.visualTonBalance * 1_000_000_000.0).rounded())
        guard balance > 0 else { return nil }
        let address = "UQ" + String(repeating: "A", count: 46)
        // Stickers on the card come from the gifts bought on the market inside the app (up to 4, pinned first).
        let spots: [(Double, Double, Double)] = [(24.0, 48.0, -12.0), (52.0, 62.0, 8.0), (80.0, 40.0, 14.0), (34.0, 80.0, -6.0)]
        var stickers: [WalletCard.Sticker] = []
        let owned = self.marketGifts.sorted { ($0.pinned ? 1 : 0) > ($1.pinned ? 1 : 0) }
        for (index, entry) in owned.prefix(spots.count).enumerated() {
            guard let unique = try? JSONDecoder().decode(StarGift.UniqueGift.self, from: entry.data) else { continue }
            let spot = spots[index]
            let item = WalletNftItem(collectionAddress: nil, address: "EQ" + entry.slug, ownerAddress: address, index: String(unique.number), name: unique.title, description: nil, image: nil, imageSmall: nil, contentUrl: nil, lottie: nil, attributes: nil, extra: nil, gift: unique)
            stickers.append(WalletCard.Sticker(coordinates: MediaArea.Coordinates(x: spot.0, y: spot.1, width: 22.0, height: 34.0, rotation: spot.2, cornerRadius: nil), nft: item))
        }
        return WalletCard(address: address, balance: balance, stickers: stickers, backgroundNft: nil)
    }

    /// Market purchase done inside the app only: takes the price from the local balance and adds the NFT to the local inventory. Returns false when the local balance is too small.
    public func buyVisualMarketGift(slug: String, price: Int64, isTon: Bool, unique: StarGift.UniqueGift? = nil, addToInventory: Bool = true) -> Bool {
        if isTon {
            let cost = Double(price) / 1_000_000_000.0
            let balance = self.visualTonBalance
            guard cost <= balance else { return false }
            self.setVisualTon(balance - cost, title: PhantomStore.localized(ru: "Покупка · ", en: "Purchase · ") + (unique.map { "\($0.title) #\($0.number)" } ?? slug))
        } else {
            guard price <= Int64(self.visualStarsBalance) else { return false }
            self.addVisualOperation(delta: -Int(price), title: PhantomStore.localized(ru: "Покупка · ", en: "Purchase · ") + (unique.map { "\($0.title) #\($0.number)" } ?? slug))
        }
        if addToInventory {
            _ = self.addVisualNFTs(slug)
            if let unique {
                self.storeMarketGift(unique)
            }
        }
        return true
    }

    /// Called when something outside the store (a downloaded gift picture) changed what the screens should draw.
    public func notifyChanged() { self.bump() }

    public var visualCard: PhantomCardState {
        get {
            guard let data = self.defaults.data(forKey: Key.card.rawValue),
                  let value = try? JSONDecoder().decode(PhantomCardState.self, from: data) else { return PhantomCardState() }
            return value
        }
        set {
            var clean = newValue
            clean.stickers = Array(clean.stickers.prefix(12))
            if let data = try? JSONEncoder().encode(clean) { self.defaults.set(data, forKey: Key.card.rawValue) }
            self.bump()
        }
    }

    /// Removes a gift from the local inventory (and from the card). Logged in the history.
    public func removeVisualGift(id: String) {
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        var gifts = self.visualGifts
        guard let index = gifts.firstIndex(where: { $0.id == id }) else { return }
        let title = gifts[index].title
        gifts.remove(at: index)
        if let entry = self.marketGifts.first(where: { "nft:" + $0.slug.lowercased() == id }) {
            self.removeMarketGift(slug: entry.slug)
        }
        if let data = try? JSONEncoder().encode(gifts) { self.defaults.set(data, forKey: Key.gifts.rawValue) }
        var card = self.visualCard
        card.stickers.removeAll(where: { $0.gift == id })
        if let data = try? JSONEncoder().encode(card) { self.defaults.set(data, forKey: Key.card.rawValue) }
        self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: PhantomStore.localized(ru: "Удалён · ", en: "Removed · ") + title, amount: 0, date: Date()))
        self.bump()
    }

    /// "Send NFT": removes the gift from the local inventory and logs a visual transfer to the given recipient. Nothing is sent through Telegram.
    public func sendVisualGift(id: String, recipient: String) {
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        var gifts = self.visualGifts
        guard let index = gifts.firstIndex(where: { $0.id == id }) else { return }
        let title = gifts[index].title
        gifts.remove(at: index)
        if let entry = self.marketGifts.first(where: { "nft:" + $0.slug.lowercased() == id }) {
            self.removeMarketGift(slug: entry.slug)
        }
        if let data = try? JSONEncoder().encode(gifts) { self.defaults.set(data, forKey: Key.gifts.rawValue) }
        var card = self.visualCard
        card.stickers.removeAll(where: { $0.gift == id })
        if let data = try? JSONEncoder().encode(card) { self.defaults.set(data, forKey: Key.card.rawValue) }
        let to = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: PhantomStore.localized(ru: "Отправка · ", en: "Sent · ") + title + (to.isEmpty ? "" : " → " + to), amount: 0, date: Date()))
        self.bump()
    }

    public func setVisualGift(_ id: String, worn: Bool? = nil, pinned: Bool? = nil) {
        self.economyLock.lock()
        defer { self.economyLock.unlock() }
        var gifts = self.visualGifts
        guard let index = gifts.firstIndex(where: { $0.id == id }) else { return }
        var operation: String?
        if let worn = worn {
            for i in gifts.indices { gifts[i].isWorn = false }
            gifts[index].isWorn = worn
            operation = (worn ? PhantomStore.localized(ru: "Надет · ", en: "Worn · ") : PhantomStore.localized(ru: "Снят · ", en: "Removed · ")) + gifts[index].title
        }
        if let pinned = pinned {
            gifts[index].isPinned = pinned
            if let entry = self.marketGifts.first(where: { "nft:" + $0.slug.lowercased() == id }) {
                self.setMarketGiftPinned(slug: entry.slug, pinned: pinned)
            }
            operation = (pinned ? PhantomStore.localized(ru: "Закреплён · ", en: "Pinned · ") : PhantomStore.localized(ru: "Откреплён · ", en: "Unpinned · ")) + gifts[index].title
        }
        if let data = try? JSONEncoder().encode(gifts) { self.defaults.set(data, forKey: Key.gifts.rawValue) }
        if let operation = operation {
            self.appendTransaction(PhantomTransaction(id: UUID().uuidString, title: operation, amount: 0, date: Date()))
        }
        self.bump()
    }

    public func setPeerCosmetic(peerId: Int64, key: String, value: String?) {
        var map = (self.defaults.dictionary(forKey: Key.peerCosmetics.rawValue) as? [String: [String: String]]) ?? [:]
        var peer = map[String(peerId)] ?? [:]
        let clean = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if clean.isEmpty { peer[key] = nil } else { peer[key] = String(clean.prefix(64)) }
        if peer.isEmpty { map[String(peerId)] = nil } else { map[String(peerId)] = peer }
        self.defaults.set(map, forKey: Key.peerCosmetics.rawValue)
        self.bump()
    }

    public func peerCosmetic(peerId: Int64, key: String) -> String? {
        let map = self.defaults.dictionary(forKey: Key.peerCosmetics.rawValue) as? [String: [String: String]]
        return map?[String(peerId)]?[key]
    }

    public static let visualGiftCatalog: [PhantomGift] = [
        PhantomGift(id: "phantom_crown", title: "Phantom Crown", symbol: "crown.fill", rarity: "Legendary", price: 900, isPinned: false, isWorn: false),
        PhantomGift(id: "neon_ghost", title: "Neon Ghost", symbol: "wand.and.stars", rarity: "Epic", price: 650, isPinned: false, isWorn: false),
        PhantomGift(id: "moon_orbit", title: "Moon Orbit", symbol: "moon.stars.fill", rarity: "Rare", price: 400, isPinned: false, isWorn: false),
        PhantomGift(id: "aurora_gem", title: "Aurora Gem", symbol: "diamond.fill", rarity: "Epic", price: 550, isPinned: false, isWorn: false),
        PhantomGift(id: "ember_cat", title: "Ember Cat", symbol: "flame.fill", rarity: "Rare", price: 350, isPinned: false, isWorn: false),
        PhantomGift(id: "violet_star", title: "Violet Star", symbol: "sparkles", rarity: "Common", price: 200, isPinned: false, isWorn: false),
        PhantomGift(id: "frost_fox", title: "Frost Fox", symbol: "snowflake", rarity: "Rare", price: 380, isPinned: false, isWorn: false),
        PhantomGift(id: "golden_trophy", title: "Golden Trophy", symbol: "trophy.fill", rarity: "Legendary", price: 1200, isPinned: false, isWorn: false),
        PhantomGift(id: "jade_leaf", title: "Jade Leaf", symbol: "leaf.fill", rarity: "Common", price: 150, isPinned: false, isWorn: false),
        PhantomGift(id: "storm_bolt", title: "Storm Bolt", symbol: "bolt.fill", rarity: "Rare", price: 420, isPinned: false, isWorn: false),
        PhantomGift(id: "rose_heart", title: "Rose Heart", symbol: "heart.fill", rarity: "Common", price: 180, isPinned: false, isWorn: false),
        PhantomGift(id: "shadow_mask", title: "Shadow Mask", symbol: "theatermasks.fill", rarity: "Epic", price: 700, isPinned: false, isWorn: false),
        PhantomGift(id: "cosmic_cube", title: "Cosmic Cube", symbol: "cube.fill", rarity: "Epic", price: 600, isPinned: false, isWorn: false),
        PhantomGift(id: "silver_bell", title: "Silver Bell", symbol: "bell.fill", rarity: "Common", price: 160, isPinned: false, isWorn: false),
        PhantomGift(id: "wild_paw", title: "Wild Paw", symbol: "pawprint.fill", rarity: "Rare", price: 300, isPinned: false, isWorn: false),
        PhantomGift(id: "ocean_drop", title: "Ocean Drop", symbol: "drop.fill", rarity: "Common", price: 140, isPinned: false, isWorn: false),
        PhantomGift(id: "watcher_eye", title: "Watcher Eye", symbol: "eye.fill", rarity: "Epic", price: 580, isPinned: false, isWorn: false),
        PhantomGift(id: "arcade_pad", title: "Arcade Pad", symbol: "gamecontroller.fill", rarity: "Rare", price: 450, isPinned: false, isWorn: false)
    ]

    public func resetAll() {
        for key in [Key.theme, .frame, .badge, .glow, .vinylSpin, .soundCloudURL, .ownName, .ownBio, .ownStatus, .ownNumber, .ownUsername, .nicknames, .notes, .starsBalance, .tonBalance, .gifts, .transactions, .peerCosmetics, .card] {
            self.defaults.removeObject(forKey: key.rawValue)
        }
        self.bump()
    }

    private func bump() {
        self.stateLock.lock()
        self.revision += 1
        let current = self.revision
        self.stateLock.unlock()
        self.promise.set(current)
        if Thread.isMainThread {
            NotificationCenter.default.post(name: PhantomStore.didChangeNotification, object: nil)
        } else {
            DispatchQueue.main.async { NotificationCenter.default.post(name: PhantomStore.didChangeNotification, object: nil) }
        }
    }

    // MARK: unlock
    // Memory only. It is set from the signed license (PhantomLicense.syncStoreUnlock) and is NEVER stored in UserDefaults,
    // so editing the app's preferences cannot unlock anything. After a restart it stays locked until the license is checked.
    public var unlockedUntil: TimeInterval {
        get { self.stateLock.lock(); defer { self.stateLock.unlock() }; return self.unlockedUntilValue }
        set {
            self.stateLock.lock()
            let changed = self.unlockedUntilValue != newValue
            self.unlockedUntilValue = newValue
            self.stateLock.unlock()
            if changed { self.bump() }
        }
    }
    public var isUnlocked: Bool { return self.unlockedUntil > Date().timeIntervalSince1970 }

    /// Id of the signed-in account, set when the account context is created. Used only for local, visual features of the own profile.
    public var ownPeerIdRaw: Int64 {
        get { self.stateLock.lock(); defer { self.stateLock.unlock() }; return self.ownPeerIdValue }
        set { self.stateLock.lock(); self.ownPeerIdValue = newValue; self.stateLock.unlock() }
    }
    private var ownPeerIdValue: Int64 = 0

    /// Local Premium look: the own account is treated as Premium inside this app (star next to the name, Premium emoji, limits).
    public func isLocalPremium(userId: Int64) -> Bool {
        guard self.isUnlocked, self.ownPeerIdRaw != 0, self.ownPeerIdRaw == userId else { return false }
        return UserDefaults.standard.bool(forKey: "phantom.localPremium")
    }

    /// Local text for MY OWN profile only. nil for anybody else, when locked, or when empty.
    public func ownText(_ key: Key, accountPeerId: Int64, peerId: Int64) -> String? {
        guard accountPeerId == peerId, self.isUnlocked else { return nil }
        let value = self.string(key)
        return value.isEmpty ? nil : value
    }

    public static func isSoundCloudURL(_ s: String) -> Bool {
        guard let url = URL(string: s), let host = url.host?.lowercased(), url.scheme?.lowercased() == "https" else { return false }
        return host == "soundcloud.com" || host.hasSuffix(".soundcloud.com") || host == "on.soundcloud.com"
    }
}

// MARK: - Look presets (own art, none of them imitates Telegram's verification mark)

public struct PhantomPalette {
    public let name: String
    public let background: UIColor
    public let accent: UIColor
    public let accent2: UIColor
}

public enum PhantomLook {
    public static let themes: [PhantomPalette] = [
        PhantomPalette(name: "Phantom", background: UIColor(red: 0.075, green: 0.08, blue: 0.105, alpha: 1), accent: UIColor(red: 0.62, green: 0.50, blue: 1.0, alpha: 1), accent2: UIColor(red: 0.35, green: 0.30, blue: 0.80, alpha: 1)),
        PhantomPalette(name: "Midnight", background: UIColor(red: 0.035, green: 0.045, blue: 0.09, alpha: 1), accent: UIColor(red: 0.35, green: 0.60, blue: 1.0, alpha: 1), accent2: UIColor(red: 0.20, green: 0.30, blue: 0.90, alpha: 1)),
        PhantomPalette(name: "Neon", background: UIColor(red: 0.055, green: 0.035, blue: 0.12, alpha: 1), accent: UIColor(red: 1.0, green: 0.25, blue: 0.85, alpha: 1), accent2: UIColor(red: 0.25, green: 0.90, blue: 1.0, alpha: 1)),
        PhantomPalette(name: "Glass", background: UIColor(red: 0.10, green: 0.11, blue: 0.15, alpha: 1), accent: UIColor(red: 0.60, green: 0.90, blue: 1.0, alpha: 1), accent2: UIColor(red: 0.80, green: 0.85, blue: 1.0, alpha: 1)),
        PhantomPalette(name: "Ember", background: UIColor(red: 0.10, green: 0.05, blue: 0.04, alpha: 1), accent: UIColor(red: 1.0, green: 0.45, blue: 0.20, alpha: 1), accent2: UIColor(red: 0.95, green: 0.20, blue: 0.30, alpha: 1)),
        PhantomPalette(name: "Aurora", background: UIColor(red: 0.03, green: 0.09, blue: 0.09, alpha: 1), accent: UIColor(red: 0.30, green: 1.0, blue: 0.70, alpha: 1), accent2: UIColor(red: 0.25, green: 0.60, blue: 1.0, alpha: 1))
    ]
    public static func palette(named name: String) -> PhantomPalette {
        return themes.first(where: { $0.name == name }) ?? themes[0]
    }
    public static var currentPalette: PhantomPalette {
        return palette(named: PhantomStore.shared.string(.theme, default: "Phantom"))
    }

    /// Own artwork colours for the PHANTOM Stars / TON / gift icons (gradient top-left to bottom-right).
    public static let starsColors: (UIColor, UIColor) = (UIColor(red: 1.0, green: 0.82, blue: 0.25, alpha: 1), UIColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 1))
    public static let tonColors: (UIColor, UIColor) = (UIColor(red: 0.25, green: 0.70, blue: 1.0, alpha: 1), UIColor(red: 0.05, green: 0.42, blue: 0.92, alpha: 1))
    public static func rarityColors(_ rarity: String) -> (UIColor, UIColor) {
        switch rarity {
        case "Legendary": return (UIColor(red: 1.0, green: 0.78, blue: 0.20, alpha: 1), UIColor(red: 0.95, green: 0.42, blue: 0.10, alpha: 1))
        case "Epic": return (UIColor(red: 0.78, green: 0.42, blue: 1.0, alpha: 1), UIColor(red: 0.42, green: 0.25, blue: 0.95, alpha: 1))
        case "Rare": return (UIColor(red: 0.30, green: 0.68, blue: 1.0, alpha: 1), UIColor(red: 0.15, green: 0.38, blue: 0.90, alpha: 1))
        default: return (UIColor(red: 0.42, green: 0.88, blue: 0.68, alpha: 1), UIColor(red: 0.18, green: 0.58, blue: 0.52, alpha: 1))
        }
    }

    /// Avatar frames: a gradient ring around the avatar (drawn locally).
    public static let frames: [String] = ["None", "Ring", "Dual", "Dashed", "Pulse", "Rainbow", "Cat", "Bear", "Crown", "Sparkle"]

    /// Own badges. SF Symbols that do not look like a verification check.
    public static let badges: [(name: String, symbol: String)] = [
        ("None", ""), ("Ghost", "eye.slash.fill"), ("Moon", "moon.stars.fill"), ("Bolt", "bolt.fill"), ("Crown", "crown.fill"), ("Orbit", "atom"), ("Flame", "flame.fill"),
        ("Cat", "pawprint.fill"), ("Paw", "pawprint.fill"), ("Sparkles", "sparkles"), ("Star", "star.fill"), ("Heart", "heart.fill"), ("Diamond", "diamond.fill"),
        ("Rocket", "paperplane.fill"), ("Cherry", "leaf.fill"), ("Skull", "eye.slash.fill"), ("Rainbow", "sun.max.fill"), ("Unicorn", "sparkles"), ("Fox", "pawprint.fill"), ("Butterfly", "leaf.fill")
    ]
    public static func badgeEmoji(named name: String) -> String? {
        switch name {
        case "Ghost": return "👻"
        case "Moon": return "🌙"
        case "Bolt": return "⚡️"
        case "Crown": return "👑"
        case "Orbit": return "⚛️"
        case "Flame": return "🔥"
        case "Cat": return "🐱"
        case "Paw": return "🐾"
        case "Sparkles": return "✨"
        case "Star": return "🌟"
        case "Heart": return "💜"
        case "Diamond": return "💎"
        case "Rocket": return "🚀"
        case "Cherry": return "🍒"
        case "Skull": return "💀"
        case "Rainbow": return "🌈"
        case "Unicorn": return "🦄"
        case "Fox": return "🦊"
        case "Butterfly": return "🦋"
        default: return nil
        }
    }
    public static func badgeSymbol(named name: String) -> String? {
        let symbol = badges.first(where: { $0.name == name })?.symbol ?? ""
        return symbol.isEmpty ? nil : symbol
    }
}
