import Foundation
import Postbox
import SwiftSignalKit

/// PHANTOM: local-only bridge between the gifts saved in PhantomStore and Telegram's own profile-gifts UI.
///
/// What it does: for every NFT the user added by link/slug it asks Telegram for the PUBLIC data of that collectible
/// (read-only `payments.getUniqueStarGift`, the same call the t.me/nft/<slug> page uses), caches it, and turns it into a
/// `ProfileGiftsContext.State.StarGift` so the native gift grid and the native gift page draw it (model, backdrop, pattern).
///
/// For another profile it shows what that person published as a PHANTOM user (PhantomSync); non-PHANTOM clients never fetch it.
///
/// What it does NOT do: nothing is written to Telegram, nothing is bought, sent or transferred, and no ownership is created.
/// The merged items exist only in this device's UI state of the user's OWN profile.
public final class PhantomLocalGifts {
    public static let shared = PhantomLocalGifts()

    private let lock = NSLock()
    private var cache: [String: StarGift.UniqueGift] = [:]
    private var inflight = Set<String>()
    private var failedAt: [String: Double] = [:]
    private let disposables = DisposableSet()

    private init() {}

    private static func slug(of gift: PhantomGift) -> String? {
        guard let link = gift.link, let last = link.split(separator: "/").last else { return nil }
        let value = String(last)
        return PhantomStore.nftSlug(from: value)
    }

    private struct Entry { let slug: String; let pin: Bool; let worn: Bool; let date: Int32 }

    /// Own profile: the user's local inventory. Another profile: the look that PHANTOM user published (PHANTOM clients only).
    private func entries(peerId: EnginePeer.Id, accountPeerId: EnginePeer.Id) -> [Entry] {
        if peerId == accountPeerId {
            return PhantomStore.shared.visualGifts.compactMap { gift in
                guard let slug = PhantomLocalGifts.slug(of: gift) else { return nil }
                return Entry(slug: slug, pin: gift.isPinned, worn: gift.isWorn, date: Int32(clamping: Int((gift.added ?? Date()).timeIntervalSince1970)))
            }
        }
        guard let look = PhantomSync.shared.look(for: peerId.id._internalGetInt64Value()) else { return [] }
        let now = Int32(clamping: Int(Date().timeIntervalSince1970))
        return look.nft.map { Entry(slug: $0.slug, pin: $0.pin, worn: $0.worn, date: now) }
    }

    /// Starts loading every slug of that profile that is not cached yet. `completion` runs (on an arbitrary queue) when one arrives.
    public func prefetch(account: Account, peerId: EnginePeer.Id, completion: @escaping () -> Void) {
        if peerId != account.peerId { PhantomSync.shared.request(peerIds: [peerId.id._internalGetInt64Value()]) }
        let now = Date().timeIntervalSince1970
        for entry in self.entries(peerId: peerId, accountPeerId: account.peerId) {
            let slug = entry.slug
            self.lock.lock()
            let skip = self.cache[slug] != nil || self.inflight.contains(slug) || (self.failedAt[slug].map { now - $0 < 600 } ?? false)
            if !skip { self.inflight.insert(slug) }
            self.lock.unlock()
            if skip { continue }
            let disposable = _internal_getUniqueStarGift(account: account, slug: slug).start(next: { [weak self] unique in
                guard let self else { return }
                self.lock.lock()
                self.cache[slug] = unique
                self.inflight.remove(slug)
                self.lock.unlock()
                completion()
            }, error: { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.inflight.remove(slug)
                self.failedAt[slug] = Date().timeIntervalSince1970
                self.lock.unlock()
            })
            self.disposables.add(disposable)
        }
    }

    /// Gifts of that profile that are already loaded, pinned first.
    public func items(peerId: EnginePeer.Id, accountPeerId: EnginePeer.Id) -> [ProfileGiftsContext.State.StarGift] {
        var result: [ProfileGiftsContext.State.StarGift] = []
        for entry in self.entries(peerId: peerId, accountPeerId: accountPeerId) {
            self.lock.lock()
            let unique = self.cache[entry.slug]
            self.lock.unlock()
            guard let unique else { continue }
            result.append(ProfileGiftsContext.State.StarGift(
                gift: .unique(unique),
                reference: .slug(slug: unique.slug),
                fromPeer: nil,
                date: entry.date,
                text: nil,
                entities: nil,
                nameHidden: false,
                savedToProfile: true,
                pinnedToTop: entry.pin,
                convertStars: nil,
                canUpgrade: false,
                canExportDate: nil,
                upgradeStars: nil,
                transferStars: nil,
                canTransferDate: nil,
                canResaleDate: nil,
                collectionIds: nil,
                prepaidUpgradeHash: nil,
                upgradeSeparate: false,
                dropOriginalDetailsStars: nil,
                number: unique.number,
                isRefunded: false,
                canCraftAt: nil
            ))
        }
        return result.sorted { ($0.pinnedToTop ? 1 : 0) > ($1.pinnedToTop ? 1 : 0) }
    }

    /// The worn local NFT as a collectible emoji status, so the native profile header draws its icon, backdrop and pattern.
    /// Only ever applied to the user's own profile header on this device; nothing is sent to Telegram.
    public func wornStatus(peerId: EnginePeer.Id, accountPeerId: EnginePeer.Id) -> PeerEmojiStatus? {
        guard let worn = self.entries(peerId: peerId, accountPeerId: accountPeerId).first(where: { $0.worn }) else { return nil }
        self.lock.lock()
        let cached = self.cache[worn.slug]
        self.lock.unlock()
        guard let unique = cached else { return nil }
        var modelFile: Int64?
        var patternFile: Int64?
        var colors: (Int32, Int32, Int32, Int32)?
        for attribute in unique.attributes {
            switch attribute {
            case let .model(_, file, _, _):
                modelFile = file.fileId.id
            case let .pattern(_, file, _):
                patternFile = file.fileId.id
            case let .backdrop(_, _, innerColor, outerColor, patternColor, textColor, _):
                colors = (innerColor, outerColor, patternColor, textColor)
            default:
                break
            }
        }
        guard let modelFile, let patternFile, let colors else { return nil }
        return PeerEmojiStatus(content: .starGift(id: unique.id, fileId: modelFile, title: unique.title, slug: unique.slug, patternFileId: patternFile, innerColor: colors.0, outerColor: colors.1, patternColor: colors.2, textColor: colors.3), expirationDate: nil)
    }

    // MARK: GRAM card

    private static func visualAddress(seed: Int64) -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        var state = UInt64(bitPattern: seed) &* 6364136223846793005 &+ 1442695040888963407
        var out = "UQ"
        for _ in 0 ..< 46 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            out.append(alphabet[Int((state >> 33) % UInt64(alphabet.count))])
        }
        return out
    }

    private func nftItem(slug: String, owner: String) -> WalletNftItem? {
        self.lock.lock()
        let unique = self.cache[slug]
        self.lock.unlock()
        guard let unique else { return nil }
        return WalletNftItem(collectionAddress: nil, address: "phantom-" + slug.lowercased(), ownerAddress: owner, index: String(unique.number),
                             name: unique.title, description: nil, image: nil, imageSmall: nil, contentUrl: nil, lottie: nil, attributes: nil, extra: nil, gift: unique)
    }

    /// The native GRAM card built from the user's local card (stickers from their NFTs, visual GRAM balance), for the user's OWN
    /// profile only. Returns `real` unchanged when there is nothing local to show. Local visual; no Telegram call.
    public func walletCard(real: WalletCard?, peerId: EnginePeer.Id, accountPeerId: EnginePeer.Id) -> WalletCard? {
        guard peerId == accountPeerId else { return real }
        let card = PhantomStore.shared.visualCard
        guard !card.stickers.isEmpty else { return real }
        let address = real?.address ?? PhantomLocalGifts.visualAddress(seed: accountPeerId.id._internalGetInt64Value())
        let gifts = PhantomStore.shared.visualGifts
        var stickers: [WalletCard.Sticker] = []
        for sticker in card.stickers.prefix(10) {
            guard let gift = gifts.first(where: { $0.id == sticker.gift }), let slug = PhantomLocalGifts.slug(of: gift),
                  let nft = self.nftItem(slug: slug, owner: address) else { continue }
            let side = max(8.0, min(60.0, 24.0 * sticker.scale))
            let coordinates = MediaArea.Coordinates(x: max(0.0, min(100.0, sticker.x * 100.0)), y: max(0.0, min(100.0, sticker.y * 100.0)),
                                                    width: side, height: side, rotation: sticker.rotation * 180.0 / Double.pi, cornerRadius: nil)
            stickers.append(WalletCard.Sticker(coordinates: coordinates, nft: nft))
        }
        guard !stickers.isEmpty else { return real }
        let balance = Int64(max(0.0, PhantomStore.shared.visualTonBalance) * 1_000_000_000.0)
        return WalletCard(address: address, balance: balance, stickers: stickers, backgroundNft: real?.backgroundNft)
    }

    /// Local (own profile) or PHANTOM-shared (another PHANTOM user's profile) items in front of the real gifts, without duplicates.
    public func merged(real: [ProfileGiftsContext.State.StarGift], peerId: EnginePeer.Id, accountPeerId: EnginePeer.Id) -> [ProfileGiftsContext.State.StarGift] {
        let local = self.items(peerId: peerId, accountPeerId: accountPeerId)
        if local.isEmpty { return real }
        var owned = Set<String>()
        for item in real {
            if case let .unique(unique) = item.gift { owned.insert(unique.slug.lowercased()) }
        }
        let extra = local.filter { item in
            if case let .unique(unique) = item.gift { return !owned.contains(unique.slug.lowercased()) }
            return true
        }
        return extra + real
    }
}
