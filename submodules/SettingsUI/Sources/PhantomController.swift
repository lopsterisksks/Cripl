import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import PromptUI
import TelegramCore

/// PHANTOM hub: access (license), look (theme, frame, badge, effects), local profile text, SoundCloud vinyl.
/// Everything is local to this device and visible only to its owner.
private enum PhantomStrings {
    private static var ru: Bool { return Locale.preferredLanguages.first?.hasPrefix("ru") ?? false }
    static var title: String { "PHANTOM" }
    static var accessHeader: String { ru ? "ДОСТУП" : "ACCESS" }
    static var access: String { ru ? "Доступ" : "Access" }
    static var enterKey: String { ru ? "Ввести ключ" : "Enter Key" }
    static var trial: String { ru ? "Пробный период 24 часа" : "24-hour Trial" }
    static var refresh: String { ru ? "Проверить" : "Check" }
    static var keyPrompt: String { ru ? "Ключ доступа" : "Access key" }
    static var locked: String { ru ? "Закрыт" : "Locked" }
    static var lookHeader: String { ru ? "ОФОРМЛЕНИЕ" : "LOOK" }
    static var theme: String { ru ? "Тема" : "Theme" }
    static var frame: String { ru ? "Рамка аватара" : "Avatar Frame" }
    static var badge: String { ru ? "Значок PHANTOM" : "PHANTOM Badge" }
    static var glow: String { ru ? "Свечение" : "Glow" }
    static var lookFooter: String { ru ? "Только на этом устройстве." : "This device only." }
    static var profileHeader: String { ru ? "МОЙ ПРОФИЛЬ (ЛОКАЛЬНО)" : "MY PROFILE (LOCAL)" }
    static var name: String { ru ? "Имя" : "Name" }
    static var bio: String { ru ? "Описание" : "Bio" }
    static var status: String { ru ? "Статус" : "Status" }
    static var number: String { ru ? "Номер" : "Number" }
    static var username: String { ru ? "Юзернейм" : "Username" }
    static var channel: String { ru ? "Канал в профиле" : "Channel in Profile" }
    static var channelHint: String { ru ? "@юзернейм публичного канала. Пустое поле убирает канал" : "@username of a public channel. Empty removes it" }
    static var channelBad: String { ru ? "Публичный канал с таким юзернеймом не найден." : "No public channel with this username." }
    static var profileFooter: String { ru ? "Видно только вам. Другие люди увидят настоящий профиль. Для чужих профилей доступны только локальные имя и заметка." : "Only you see this. Other people see your real profile. For other people only a local name and note exist (in the contact's profile)." }
    static var musicHeader: String { ru ? "SOUNDCLOUD" : "SOUNDCLOUD" }
    static var trackURL: String { ru ? "Ссылка на трек" : "Track Link" }
    static var spin: String { ru ? "Вращать пластинку" : "Spin Vinyl" }
    static var openTrack: String { ru ? "Открыть в SoundCloud" : "Open in SoundCloud" }
    static var playInApp: String { ru ? "Играть в приложении" : "Play in App" }
    static var badURL: String { ru ? "Нужна ссылка https://soundcloud.com/…" : "A https://soundcloud.com/… link is required" }
    static var reset: String { ru ? "Очистить всё оформление" : "Clear All Customization" }
    static var deviceId: String { ru ? "ID устройства (нажми, чтобы скопировать)" : "Device ID (tap to copy)" }
    static var back: String { ru ? "Назад" : "Back" }
    static var lookPage: String { ru ? "Оформление" : "Look" }
    static var profilePage: String { ru ? "Мой профиль" : "My Profile" }
    static var musicPage: String { ru ? "SoundCloud" : "SoundCloud" }
    static var economyPage: String { ru ? "Звёзды и GRAM" : "Stars & GRAM" }
    static var giftsPage: String { ru ? "NFT и подарки" : "NFT & Gifts" }
    static var historyPage: String { ru ? "История операций" : "Transaction History" }
    static var visualOnly: String { ru ? "Баланс хранится только на этом устройстве." : "Balance is stored on this device only." }
    static var giftFooter: String { ru ? "Подарки и NFT хранятся только на этом устройстве." : "Gifts and NFTs are stored on this device only." }
    static var empty: String { ru ? "Не задано" : "Not set" }
    static var off: String { ru ? "Нет" : "None" }
    static var starsTitle: String { "Stars · PHANTOM" }
    static var tonTitle: String { "GRAM · PHANTOM" }
    static var balanceHint: String { ru ? "Только число" : "Numbers only" }
    static var addOperation: String { ru ? "Добавить операцию" : "Add Operation" }
    static var operationHint: String { ru ? "+100 или -50" : "+100 or -50" }
    static var addNFT: String { ru ? "Добавить NFT" : "Add NFT" }
    static var craft: String { ru ? "Крафт подарков" : "Craft Gifts" }
    static var nftHint: String { ru ? "Ссылки или slug через пробел" : "Links or slugs separated by spaces" }
    static var nftBad: String { ru ? "Не нашёл ни одной новой ссылки. Нужен вид https://t.me/nft/PlushPepe-49 или PlushPepe-49 (повторы и переполнение инвентаря пропускаются)." : "No new links found. Use https://t.me/nft/PlushPepe-49 or PlushPepe-49 (duplicates and a full inventory are skipped)." }
    static var cardTitle: String { ru ? "Оформить карточку GRAM" : "Design GRAM Card" }
    static var myGiftsTitle: String { ru ? "Мои подарки" : "My Gifts" }
    static var noGifts: String { ru ? "Пока пусто. Добавьте подарок на странице «NFT и подарки»." : "Nothing here yet. Add a gift on the “NFT & Gifts” page." }
    static var takeOff: String { ru ? "Снять" : "Take Off" }
    static var unpin: String { ru ? "Открепить" : "Unpin" }
    static var removeGift: String { ru ? "Убрать из инвентаря" : "Remove from Inventory" }
    static var buy: String { ru ? "Купить" : "Buy" }
    static var owned: String { ru ? "Уже получен" : "Owned" }
    static var wear: String { ru ? "Носить" : "Wear" }
    static var worn: String { ru ? "Надет" : "Worn" }
    static var notWorn: String { ru ? "Не надет" : "Not worn" }
    static var pin: String { ru ? "Закрепить" : "Pin" }
    static var pinned: String { ru ? "Закреплён" : "Pinned" }
    static var notPinned: String { ru ? "Не закреплён" : "Not pinned" }
    static var inventory: String { ru ? "инвентарь PHANTOM" : "PHANTOM inventory" }
    static var starsOperations: String { ru ? "Мои операции звёзд" : "My Stars operations" }
    static var tonOperations: String { ru ? "Мои операции GRAM" : "My GRAM operations" }
    static var historyEmpty: String { ru ? "История пока пуста" : "No history yet" }
    static var notEnough: String { ru ? "Недостаточно звёзд или подарок уже есть." : "Not enough Stars, or the gift is already owned." }
}

private final class PhantomArguments {
    let toggle: (PhantomStore.Key, Bool) -> Void
    let tap: (Int32) -> Void
    init(toggle: @escaping (PhantomStore.Key, Bool) -> Void, tap: @escaping (Int32) -> Void) {
        self.toggle = toggle
        self.tap = tap
    }
}

private enum PhantomEntry: ItemListNodeEntry {
    case header(Int32, String)
    case row(Int32, String, String, String, Int)                     // id, title, label, SF symbol, color index
    case toggle(Int32, String, Bool, String)                         // id, title, value, key raw
    case footer(Int32, String)
    case destructive(Int32, String)

    var section: ItemListSectionId { return 0 }

    var stableId: Int32 {
        switch self {
        case let .header(id, _), let .row(id, _, _, _, _), let .toggle(id, _, _, _), let .footer(id, _), let .destructive(id, _): return id
        }
    }

    static func <(lhs: PhantomEntry, rhs: PhantomEntry) -> Bool { return lhs.stableId < rhs.stableId }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! PhantomArguments
        switch self {
        case let .header(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .row(id, title, label, symbol, color):
            let palette: [UIColor] = [.systemPurple, .systemBlue, .systemPink, .systemOrange, .systemGreen, .systemIndigo, .systemRed, .systemTeal]
            let icon: UIImage?
            if symbol.hasPrefix("art:") {
                icon = phantomGiftIcon(giftId: String(symbol.dropFirst(4)))
            } else if symbol.hasPrefix("brand:") {
                icon = phantomBrandIcon(kind: String(symbol.dropFirst(6)))
            } else {
                icon = symbol.isEmpty ? nil : phantomSymbolIcon(systemName: symbol, color: palette[color % palette.count])
            }
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: icon, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.tap(id)
            })
        case let .toggle(_, title, value, raw):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                if let key = PhantomStore.Key(rawValue: raw) { arguments.toggle(key, value) }
            })
        case let .footer(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .destructive(id, title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.tap(id)
            })
        }
    }
}

// Row ids (also used by tap handling)
private enum PhantomRow {
    static let refresh: Int32 = 11, enterKey: Int32 = 12, trial: Int32 = 13, deviceId: Int32 = 15
    static let theme: Int32 = 21, frame: Int32 = 22, badge: Int32 = 23
    static let name: Int32 = 31, bio: Int32 = 32, status: Int32 = 33, number: Int32 = 34, username: Int32 = 35
    static let track: Int32 = 41, openTrack: Int32 = 44
    // The list is sorted by stableId, so the ids below follow the on-screen order of every page.
    static let economy: Int32 = 64, gifts: Int32 = 65
    static let starsBalance: Int32 = 54, tonBalance: Int32 = 55, openCard: Int32 = 56, addOperation: Int32 = 57, history: Int32 = 58, historyStars: Int32 = 59, historyTon: Int32 = 63, addNFT: Int32 = 66, myGifts: Int32 = 67, sendNFT: Int32 = 68
    static let buyGiftBase: Int32 = 100        // 100 ..< 300: one row per catalog gift
    static let myGiftBase: Int32 = 500           // 500 ..< 700: one row per owned gift on the "My gifts" page
    static let manageGiftBase: Int32 = 300     // 300 ..< 500: wear (even) and pin (odd) rows, two per owned gift
    static let reset: Int32 = 71
    static let localPremium: Int32 = 36
    static let channel: Int32 = 37
    static let craft: Int32 = 38
    static let back: Int32 = 1
    static let pageProfile: Int32 = 61, pageLook: Int32 = 62, pageMusic: Int32 = 63
}

private func syncUnlock() { PhantomLicense.shared.syncStoreUnlock() }

private func phantomReasonText(_ reason: String) -> String {
    let ru = Locale.preferredLanguages.first?.hasPrefix("ru") ?? false
    let parts = reason.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
    let detail = parts.count > 1 ? parts[1] : ""
    let why = detail.isEmpty ? "" : (ru ? "\nПричина: " : "\nReason: ") + detail
    switch parts[0] {
    case "banned": return (ru ? "Вы получили бан по устройству." : "This device has been banned.") + why
    case "revoked": return (ru ? "Ваш ключ отозван." : "Your key has been revoked.") + why
    case "need_online": return ru ? "Нужно подключение к интернету для проверки доступа." : "An internet connection is needed to verify access."
    case "invalid_key": return ru ? "Неверный ключ." : "Invalid key."
    case "expired": return ru ? "Срок действия ключа истёк (или его не активировали вовремя)." : "This key has expired (or was not activated in time)."
    case "trial_used": return ru ? "Пробный период уже использован." : "The trial has already been used."
    default: return reason
    }
}

private func phantomAccessLabel() -> String {
    switch PhantomLicense.shared.access {
    case let .active(plan, expires):
        let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .none
        return "\(plan) · \(f.string(from: expires))"
    case let .locked(reason):
        if reason.hasPrefix("banned") { return (Locale.preferredLanguages.first?.hasPrefix("ru") ?? false) ? "Бан" : "Banned" }
        if reason.hasPrefix("revoked") { return (Locale.preferredLanguages.first?.hasPrefix("ru") ?? false) ? "Ключ отозван" : "Key revoked" }
        return PhantomStrings.locked
    }
}

private enum PhantomPage { case hub, look, profile, music, economy, gifts, myGifts, history, historyStars, historyTon }

private func phantomEntries(page: PhantomPage) -> [PhantomEntry] {
    let s = PhantomStore.shared
    func v(_ k: PhantomStore.Key, _ fallback: String = PhantomStrings.empty) -> String {
        let x = s.string(k); return x.isEmpty ? fallback : x
    }
    var e: [PhantomEntry] = []
    switch page {
    case .hub:
        // Same layout as the menu in the reference video: access, then the sections, then the red reset.
        e.append(.row(PhantomRow.refresh, PhantomStrings.access, phantomAccessLabel(), "lock.shield.fill", 4))
        e.append(.row(PhantomRow.enterKey, PhantomStrings.enterKey, "", "key.fill", 3))
        // The 24-hour trial is switched off (no trial row). The code stays so it can be turned back on.
        e.append(.row(PhantomRow.deviceId, PhantomStrings.deviceId, String(PhantomLicense.shared.deviceId.prefix(8)), "iphone", 7))
        // Everything below needs an active key (checked offline against the signed token).
        guard PhantomLicense.shared.isActive else { return e }
        e.append(.header(16, ""))
        e.append(.row(PhantomRow.pageProfile, PhantomStrings.profilePage, "", "person.crop.circle.fill", 1))
        e.append(.row(PhantomRow.pageLook, PhantomStrings.lookPage, v(.theme, "Phantom"), "paintpalette.fill", 0))
        e.append(.row(PhantomRow.pageMusic, PhantomStrings.musicPage, "", "opticaldisc.fill", 3))
        e.append(.row(PhantomRow.economy, PhantomStrings.economyPage, "\(s.visualStarsBalance) ⭐", "brand:stars", 2))
        e.append(.row(PhantomRow.gifts, PhantomStrings.giftsPage, "\(s.visualGifts.count)", "brand:gift:Epic:gift.fill", 1))
        e.append(.header(70, ""))
        e.append(.destructive(PhantomRow.reset, PhantomStrings.reset))
    case .look:
        e.append(.row(PhantomRow.back, PhantomStrings.back, "", "chevron.backward", 1))
        e.append(.header(20, PhantomStrings.lookHeader))
        e.append(.row(PhantomRow.theme, PhantomStrings.theme, v(.theme, "Phantom"), "paintpalette.fill", 0))
        e.append(.row(PhantomRow.frame, PhantomStrings.frame, v(.frame, PhantomStrings.off), "circle.dashed", 5))
        e.append(.row(PhantomRow.badge, PhantomStrings.badge, v(.badge, PhantomStrings.off), "moon.stars.fill", 2))
        e.append(.toggle(24, PhantomStrings.glow, s.bool(.glow, default: true), PhantomStore.Key.glow.rawValue))
    case .profile:
        e.append(.row(PhantomRow.back, PhantomStrings.back, "", "chevron.backward", 1))
        e.append(.header(30, PhantomStrings.profileHeader))
        e.append(.row(PhantomRow.name, PhantomStrings.name, v(.ownName), "person.fill", 1))
        e.append(.row(PhantomRow.bio, PhantomStrings.bio, v(.ownBio), "text.alignleft", 5))
        e.append(.row(PhantomRow.status, PhantomStrings.status, v(.ownStatus), "bubble.left.fill", 4))
        e.append(.row(PhantomRow.number, PhantomStrings.number, v(.ownNumber), "phone.fill", 4))
        e.append(.row(PhantomRow.username, PhantomStrings.username, v(.ownUsername), "at", 3))
        e.append(.row(PhantomRow.localPremium, "Premium", PhantomLocalPremium.isOn ? "Вкл." : "Выкл.", "star.circle.fill", 4))
        e.append(.row(PhantomRow.channel, PhantomStrings.channel, v(.ownChannel), "megaphone.fill", 6))
    case .music:
        e.append(.row(PhantomRow.back, PhantomStrings.back, "", "chevron.backward", 1))
        e.append(.header(40, PhantomStrings.musicHeader))
        e.append(.row(PhantomRow.track, PhantomStrings.trackURL, v(.soundCloudURL), "link", 3))
        e.append(.toggle(43, PhantomStrings.spin, s.bool(.vinylSpin, default: true), PhantomStore.Key.vinylSpin.rawValue))
        if !s.string(.soundCloudURL).isEmpty {
            e.append(.row(PhantomRow.openTrack, PhantomStrings.playInApp, "", "play.circle.fill", 3))
        }
    case .economy:
        e.append(.row(PhantomRow.back, PhantomStrings.back, "", "chevron.backward", 1))
        e.append(.header(50, PhantomStrings.economyPage))
        e.append(.row(PhantomRow.starsBalance, PhantomStrings.starsTitle, "\(s.visualStarsBalance)", "brand:stars", 2))
        e.append(.row(PhantomRow.tonBalance, PhantomStrings.tonTitle, String(format: "%.2f GRAM", s.visualTonBalance), "brand:ton", 3))
        e.append(.row(PhantomRow.addOperation, PhantomStrings.addOperation, "", "plus.circle.fill", 4))
        e.append(.row(PhantomRow.historyStars, PhantomStrings.starsOperations, "", "brand:stars", 1))
        e.append(.row(PhantomRow.historyTon, PhantomStrings.tonOperations, "", "brand:ton", 2))
        e.append(.row(PhantomRow.history, PhantomStrings.historyPage, "", "clock.arrow.circlepath", 3))
    case .gifts:
        e.append(.row(PhantomRow.back, PhantomStrings.back, "", "chevron.backward", 1))
        e.append(.header(60, PhantomStrings.giftsPage))
        let owned = s.visualGifts
        e.append(.footer(61, "\(owned.count) · \(PhantomStrings.inventory)"))
        e.append(.row(PhantomRow.addNFT, PhantomStrings.addNFT, "", "link.badge.plus", 1))
        e.append(.row(PhantomRow.craft, PhantomStrings.craft, "\(s.marketGifts.count) NFT", "hammer.fill", 2))
    case .myGifts:
        e.append(.row(PhantomRow.back, PhantomStrings.back, "", "chevron.backward", 1))
        e.append(.header(90, PhantomStrings.myGiftsTitle))
        let owned = Array(s.visualGifts.reversed())
        if owned.isEmpty {
            e.append(.footer(91, PhantomStrings.noGifts))
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            for (index, gift) in owned.prefix(100).enumerated() {
                var label = gift.isWorn ? PhantomStrings.worn : (gift.isPinned ? PhantomStrings.pinned : "")
                if let added = gift.added { label += (label.isEmpty ? "" : " · ") + formatter.string(from: added) }
                e.append(.row(PhantomRow.myGiftBase + Int32(index), gift.title, label, "art:" + gift.id, index))
            }
        }
    case .history, .historyStars, .historyTon:
        e.append(.row(PhantomRow.back, PhantomStrings.back, "", "chevron.backward", 1))
        e.append(.header(80, page == .historyStars ? PhantomStrings.starsOperations : (page == .historyTon ? PhantomStrings.tonOperations : PhantomStrings.historyPage)))
        let history = s.visualTransactions.filter { page == .historyStars ? $0.tonDelta == nil : (page == .historyTon ? $0.tonDelta != nil : true) }
        if history.isEmpty {
            e.append(.footer(81, PhantomStrings.historyEmpty))
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            for (index, transaction) in history.prefix(30).enumerated() {
                let amount: String
                let symbol: String
                if let ton = transaction.tonDelta {
                    amount = String(format: "%+.2f GRAM", ton)
                    symbol = "brand:ton"
                } else {
                    amount = transaction.amount > 0 ? "+\(transaction.amount) ⭐" : "\(transaction.amount) ⭐"
                    symbol = transaction.amount != 0 ? "brand:stars" : "clock.fill"
                }
                e.append(.row(200 + Int32(index), transaction.title, "\(amount) · \(formatter.string(from: transaction.date))", symbol, index))
            }
        }
    }
    return e
}

public func phantomController(context: AccountContext) -> ViewController {
    return phantomPageController(context: context, page: .hub)
}

/// Opens the "Stars and GRAM" page of PHANTOM directly (used by the "My money" row in Settings).
public func phantomMoneyController(context: AccountContext) -> ViewController {
    return phantomPageController(context: context, page: .economy)
}

private func phantomPageController(context: AccountContext, page: PhantomPage) -> ViewController {
    var pushImpl: ((ViewController) -> Void)?
    var presentImpl: ((ViewController) -> Void)?
    var popImpl: (() -> Void)?
    let refresh = ValuePromise<Int>(0, ignoreRepeated: false)
    var rev = 0
    func reload() { rev += 1; refresh.set(rev) }

    func edit(_ title: String, _ key: PhantomStore.Key) {
        presentImpl?(promptController(context: context, text: title, value: PhantomStore.shared.string(key), characterLimit: PhantomStore.limit(for: key) ?? 300, apply: { value in
            if let value = value { PhantomStore.shared.set(key, value) }
        }))
    }
    func pick(_ title: String, _ options: [String], _ key: PhantomStore.Key, _ current: String) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        for option in options {
            alert.addAction(UIAlertAction(title: option == current ? "✓ " + option : option, style: .default, handler: { _ in
                PhantomStore.shared.set(key, option)
            }))
        }
        alert.addAction(UIAlertAction(title: PhantomStrings.back, style: .cancel))
        context.sharedContext.applicationBindings.presentNativeController(alert)
    }
    func showAccess(_ access: PhantomAccess) {
        syncUnlock()
        reload()
        if case .locked(let reason) = access, reason != "no_license" {
            presentImpl?(textAlertController(context: context, title: PhantomStrings.access, text: phantomReasonText(reason), actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]))
        }
    }

    let arguments = PhantomArguments(
        toggle: { key, value in PhantomStore.shared.set(key, value) },
        tap: { id in
            let s = PhantomStore.shared
            switch id {
            case PhantomRow.refresh: PhantomLicense.shared.perform(.check, completion: showAccess)
            case PhantomRow.trial: PhantomLicense.shared.perform(.trial, completion: showAccess)
            case PhantomRow.enterKey:
                presentImpl?(promptController(context: context, text: PhantomStrings.keyPrompt, value: nil, characterLimit: 600, apply: { value in
                    if let key = value, !key.isEmpty {
                        PhantomLicense.shared.perform(.activate(key: key), completion: { access in
                            showAccess(access)
                            if case .active = access {
                                presentImpl?(textAlertController(context: context, title: "Спасибо!", text: "Доступ активирован. Спасибо, что выбрали PHANTOM.", actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]))
                            }
                        })
                    }
                }))
            case PhantomRow.theme: pick(PhantomStrings.theme, PhantomLook.themes.map { $0.name }, .theme, s.string(.theme, default: "Phantom"))
            case PhantomRow.frame: pick(PhantomStrings.frame, PhantomLook.frames, .frame, s.string(.frame, default: "None"))
            case PhantomRow.badge: pick(PhantomStrings.badge, PhantomLook.badges.map { $0.name }, .badge, s.string(.badge, default: "None"))
            case PhantomRow.name: edit(PhantomStrings.name, .ownName)
            case PhantomRow.bio: edit(PhantomStrings.bio, .ownBio)
            case PhantomRow.status: edit(PhantomStrings.status, .ownStatus)
            case PhantomRow.number: edit(PhantomStrings.number, .ownNumber)
            case PhantomRow.username: edit(PhantomStrings.username, .ownUsername)
            case PhantomRow.channel:
                presentImpl?(promptController(context: context, text: PhantomStrings.channelHint, value: s.string(.ownChannel), placeholder: "@channel", characterLimit: 40, apply: { value in
                    guard let value = value else { return }
                    let name = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "@", with: "").replacingOccurrences(of: "https://t.me/", with: "")
                    if name.isEmpty {
                        PhantomStore.shared.set(.ownChannel, "")
                        PhantomStore.shared.localChannelPeerIdRaw = 0
                        return
                    }
                    let _ = (context.engine.peers.resolvePeerByName(name: name, referrer: nil)
                    |> deliverOnMainQueue).start(next: { result in
                        guard case let .result(peer) = result else { return }
                        if let peer = peer, case let .channel(channel) = peer, case .broadcast = channel.info {
                            PhantomStore.shared.set(.ownChannel, "@" + name)
                            PhantomStore.shared.localChannelPeerIdRaw = peer.id.toInt64()
                        } else {
                            let alert = UIAlertController(title: nil, message: PhantomStrings.channelBad, preferredStyle: .alert)
                            alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                            context.sharedContext.applicationBindings.presentNativeController(alert)
                        }
                    })
                }))
            case PhantomRow.track:
                presentImpl?(promptController(context: context, text: PhantomStrings.trackURL, value: s.string(.soundCloudURL), placeholder: "https://soundcloud.com/…", characterLimit: 300, apply: { value in
                    guard let value = value else { return }
                    if value.isEmpty || PhantomStore.isSoundCloudURL(value) {
                        s.set(.soundCloudURL, value)
                    } else {
                        presentImpl?(textAlertController(context: context, title: nil, text: PhantomStrings.badURL, actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]))
                    }
                }))
            case PhantomRow.openTrack:
                let player = PhantomPlayerController(trackURL: s.string(.soundCloudURL), spinEnabled: s.bool(.vinylSpin, default: true))
                context.sharedContext.applicationBindings.presentNativeController(player)
            case PhantomRow.sendNFT:
                let owned = PhantomStore.shared.visualGifts
                guard !owned.isEmpty else { break }
                let alert = UIAlertController(title: "Отправить NFT", message: nil, preferredStyle: .alert)
                for gift in owned.prefix(30) {
                    alert.addAction(UIAlertAction(title: gift.title, style: .default, handler: { _ in
                        presentImpl?(promptController(context: context, text: "Кому (@username)", value: nil, placeholder: "@username", characterLimit: 64, apply: { value in
                            guard let value = value else { return }
                            PhantomStore.shared.sendVisualGift(id: gift.id, recipient: value)
                            reload()
                        }))
                    }))
                }
                alert.addAction(UIAlertAction(title: PhantomStrings.back, style: .cancel))
                context.sharedContext.applicationBindings.presentNativeController(alert)
            case PhantomRow.localPremium:
                PhantomLocalPremium.isOn = !PhantomLocalPremium.isOn
                reload()
            case PhantomRow.reset:
                presentImpl?(textAlertController(context: context, title: nil, text: PhantomStrings.reset + "?", actions: [
                    TextAlertAction(type: .destructiveAction, title: PhantomStrings.reset, action: { s.resetAll(); reload() }),
                    TextAlertAction(type: .genericAction, title: PhantomStrings.back, action: {})
                ]))
            case PhantomRow.back: popImpl?()
            case PhantomRow.deviceId: UIPasteboard.general.string = PhantomLicense.shared.deviceId
            case PhantomRow.pageLook: pushImpl?(phantomPageController(context: context, page: .look))
            case PhantomRow.pageProfile: pushImpl?(phantomPageController(context: context, page: .profile))
            case PhantomRow.pageMusic: pushImpl?(phantomPageController(context: context, page: .music))
            case PhantomRow.economy: pushImpl?(phantomPageController(context: context, page: .economy))
            case PhantomRow.gifts: pushImpl?(phantomPageController(context: context, page: .gifts))
            case PhantomRow.history: pushImpl?(phantomPageController(context: context, page: .history))
            case PhantomRow.historyStars: pushImpl?(phantomPageController(context: context, page: .historyStars))
            case PhantomRow.historyTon: pushImpl?(phantomPageController(context: context, page: .historyTon))
            case PhantomRow.openCard:
                context.sharedContext.applicationBindings.presentNativeController(PhantomCardController())
            case PhantomRow.myGifts: pushImpl?(phantomPageController(context: context, page: .myGifts))
            case PhantomRow.addOperation:
                presentImpl?(promptController(context: context, text: PhantomStrings.addOperation, value: nil, placeholder: PhantomStrings.operationHint, characterLimit: 12, apply: { value in
                    guard let value = value, let delta = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
                    PhantomStore.shared.addVisualOperation(delta: delta)
                }))
            case PhantomRow.craft:
                context.sharedContext.applicationBindings.presentNativeController(PhantomCraftController())
            case PhantomRow.addNFT:
                presentImpl?(promptController(context: context, text: PhantomStrings.addNFT, value: nil, placeholder: PhantomStrings.nftHint, characterLimit: 2000, apply: { value in
                    guard let value = value, !value.isEmpty else { return }
                    if PhantomStore.shared.addVisualNFTs(value) == 0 {
                        presentImpl?(textAlertController(context: context, title: "PHANTOM", text: PhantomStrings.nftBad, actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]))
                    } else {
                        // Download the full gift data so the NFT shows on the profile Gifts tab and as a card sticker.
                        for token in value.components(separatedBy: CharacterSet(charactersIn: " \t\n\r,;")) where !token.isEmpty {
                            guard let slug = PhantomStore.nftSlug(from: token) else { continue }
                            let _ = (context.engine.payments.getUniqueStarGift(slug: slug)
                            |> deliverOnMainQueue).start(next: { gift in
                                PhantomStore.shared.storeMarketGift(gift)
                            })
                        }
                    }
                }))
            case PhantomRow.starsBalance:
                presentImpl?(promptController(context: context, text: PhantomStrings.starsTitle, value: String(s.visualStarsBalance), placeholder: PhantomStrings.balanceHint, characterLimit: 12, apply: { value in
                    guard let value = value, let amount = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
                    PhantomStore.shared.setVisualStars(amount)
                }))
            case PhantomRow.tonBalance:
                presentImpl?(promptController(context: context, text: PhantomStrings.tonTitle, value: String(format: "%.2f", s.visualTonBalance), placeholder: PhantomStrings.balanceHint, characterLimit: 14, apply: { value in
                    guard let value = value else { return }
                    let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
                    guard let amount = Double(normalized) else { return }
                    PhantomStore.shared.setVisualTon(amount)
                }))
            default:
                if id >= PhantomRow.buyGiftBase && id < PhantomRow.manageGiftBase {
                    let index = Int(id - PhantomRow.buyGiftBase)
                    let catalog = PhantomStore.visualGiftCatalog
                    if index < catalog.count, !s.purchaseVisualGift(id: catalog[index].id) {
                        presentImpl?(textAlertController(context: context, title: "PHANTOM", text: PhantomStrings.notEnough, actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]))
                    }
                } else if id >= PhantomRow.myGiftBase && id < PhantomRow.myGiftBase + 200 {
                    let owned = Array(s.visualGifts.reversed())
                    let index = Int(id - PhantomRow.myGiftBase)
                    if index < owned.count {
                        let gift = owned[index]
                        let alert = UIAlertController(title: gift.title, message: nil, preferredStyle: .alert)
                        alert.addAction(UIAlertAction(title: (gift.isWorn ? PhantomStrings.takeOff : PhantomStrings.wear), style: .default, handler: { _ in s.setVisualGift(gift.id, worn: !gift.isWorn) }))
                        alert.addAction(UIAlertAction(title: (gift.isPinned ? PhantomStrings.unpin : PhantomStrings.pin), style: .default, handler: { _ in s.setVisualGift(gift.id, pinned: !gift.isPinned) }))
                        alert.addAction(UIAlertAction(title: PhantomStrings.removeGift, style: .destructive, handler: { _ in s.removeVisualGift(id: gift.id) }))
                        alert.addAction(UIAlertAction(title: PhantomStrings.back, style: .cancel))
                        context.sharedContext.applicationBindings.presentNativeController(alert)
                    }
                } else if id >= PhantomRow.manageGiftBase && id < PhantomRow.manageGiftBase + 200 {
                    let offset = Int(id - PhantomRow.manageGiftBase)
                    let index = offset / 2
                    let gifts = s.visualGifts
                    if index < gifts.count {
                        if offset % 2 == 0 {
                            s.setVisualGift(gifts[index].id, worn: !gifts[index].isWorn)
                        } else {
                            s.setVisualGift(gifts[index].id, pinned: !gifts[index].isPinned)
                        }
                    }
                }
            }
        }
    )

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, PhantomStore.shared.changes, refresh.get())
    |> map { presentationData, _, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text({ switch page { case .hub: return PhantomStrings.title; case .look: return PhantomStrings.lookPage; case .profile: return PhantomStrings.profilePage; case .music: return PhantomStrings.musicPage; case .economy: return PhantomStrings.economyPage; case .gifts: return PhantomStrings.giftsPage; case .myGifts: return PhantomStrings.myGiftsTitle; case .history: return PhantomStrings.historyPage; case .historyStars: return PhantomStrings.starsOperations; case .historyTon: return PhantomStrings.tonOperations } }()), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: phantomEntries(page: page), style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }

    syncUnlock()
    if page == .hub { PhantomLicense.shared.perform(.check, completion: { _ in syncUnlock(); reload() }) }
    let controller = ItemListController(context: context, state: signal)
    pushImpl = { [weak controller] c in (controller?.navigationController as? NavigationController)?.pushViewController(c) }
    popImpl = { [weak controller] in _ = (controller?.navigationController as? NavigationController)?.popViewController(animated: true) }
    presentImpl = { [weak controller] c in controller?.present(c, in: .window(.root)) }
    return controller
}

/// A small native text editor (alert with a text field) for local names and notes. Empty text clears the value.
public func phantomPresentTextEditor(context: AccountContext, title: String, value: String, limit: Int, apply: @escaping (String) -> Void) {
    let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
    alert.addTextField { field in
        field.text = value
        field.clearButtonMode = .whileEditing
    }
    alert.addAction(UIAlertAction(title: (Locale.preferredLanguages.first?.hasPrefix("ru") ?? false) ? "Отмена" : "Cancel", style: .cancel))
    alert.addAction(UIAlertAction(title: (Locale.preferredLanguages.first?.hasPrefix("ru") ?? false) ? "Сохранить" : "Save", style: .default, handler: { _ in
        apply(String((alert.textFields?.first?.text ?? "").prefix(limit)))
    }))
    context.sharedContext.applicationBindings.presentNativeController(alert)
}

/// Square coloured icon with a white SF Symbol, like the icons in Settings.
public func phantomSymbolIcon(systemName: String, color: UIColor) -> UIImage? {
    let size = CGSize(width: 29.0, height: 29.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        let rect = CGRect(origin: .zero, size: size)
        color.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: 7.0).fill()
        let config = UIImage.SymbolConfiguration(pointSize: 15.0, weight: .medium)
        if let symbol = UIImage(systemName: systemName, withConfiguration: config)?.withTintColor(.white, renderingMode: .alwaysOriginal) {
            let s = symbol.size
            symbol.draw(in: CGRect(x: (size.width - s.width) / 2.0, y: (size.height - s.height) / 2.0, width: s.width, height: s.height))
        }
    }
}

/// PHANTOM's own artwork for Stars, TON and gifts: a gradient tile with a drawn star / TON gem / SF Symbol.
/// kind: "stars", "ton" or "gift:<Rarity>:<SF symbol>". Colours come from PhantomLook (not Telegram's brand assets).
public func phantomBrandIcon(kind: String) -> UIImage? {
    let size = CGSize(width: 29.0, height: 29.0)
    let parts = kind.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
    let kindName = parts.first ?? ""
    let colors: (UIColor, UIColor)
    switch kindName {
    case "stars": colors = PhantomLook.starsColors
    case "ton": colors = PhantomLook.tonColors
    default: colors = PhantomLook.rarityColors(parts.count > 1 ? parts[1] : "")
    }
    return UIGraphicsImageRenderer(size: size).image { renderer in
        let cg = renderer.cgContext
        let rect = CGRect(origin: .zero, size: size)
        cg.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: 7.0).addClip()
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [colors.0.cgColor, colors.1.cgColor] as CFArray, locations: [0.0, 1.0]) {
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0.0, y: 0.0), end: CGPoint(x: size.width, y: size.height), options: [])
        }
        cg.restoreGState()
        UIColor.white.setFill()
        switch kindName {
        case "stars":
            let star = UIBezierPath()
            for i in 0 ..< 10 {
                let angle = -CGFloat.pi / 2.0 + CGFloat(i) * CGFloat.pi / 5.0
                let radius: CGFloat = i % 2 == 0 ? 9.0 : 3.9
                let point = CGPoint(x: 14.5 + cos(angle) * radius, y: 14.7 + sin(angle) * radius)
                if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.close()
            star.fill()
        case "ton":
            let gem = UIBezierPath()
            gem.move(to: CGPoint(x: 8.0, y: 9.0))
            gem.addLine(to: CGPoint(x: 21.0, y: 9.0))
            gem.addLine(to: CGPoint(x: 14.5, y: 21.0))
            gem.close()
            gem.fill()
            let split = UIBezierPath()
            split.move(to: CGPoint(x: 14.5, y: 9.0))
            split.addLine(to: CGPoint(x: 14.5, y: 19.5))
            split.lineWidth = 1.4
            colors.1.setStroke()
            split.stroke()
        default:
            let symbolName = parts.count > 2 ? parts[2] : "gift.fill"
            let config = UIImage.SymbolConfiguration(pointSize: 15.0, weight: .medium)
            if let symbol = UIImage(systemName: symbolName, withConfiguration: config)?.withTintColor(.white, renderingMode: .alwaysOriginal) {
                let s = symbol.size
                symbol.draw(in: CGRect(x: (size.width - s.width) / 2.0, y: (size.height - s.height) / 2.0, width: s.width, height: s.height))
            }
        }
    }
}
