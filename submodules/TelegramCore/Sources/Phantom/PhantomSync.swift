import Foundation
import SwiftSignalKit

/// PHANTOM: cosmetic "looks" shared between PHANTOM clients through the PHANTOM server (never through Telegram).
/// A client publishes which NFT slugs are pinned / worn on its own profile; other PHANTOM clients (valid license) fetch it
/// for the people they look at. People without PHANTOM see nothing: the server refuses reads without a valid license, and no
/// Telegram data is touched. Shown as PHANTOM visuals, not as real Telegram ownership.
public final class PhantomSync {
    public static let shared = PhantomSync()

    public struct Look: Equatable {
        public struct Item: Equatable { public let slug: String; public let pin: Bool; public let worn: Bool }
        public let nft: [Item]
        public let badge: String
    }

    // Set by the license layer (SettingsUI), which owns the device id and the server address.
    public var baseURL: (() -> URL?) = { nil }
    public var deviceId: (() -> String) = { "" }
    public var isActive: (() -> Bool) = { false }

    private let lock = NSLock()
    private var accountId: Int64?
    private var observer: NSObjectProtocol?
    private var looks: [Int64: (look: Look?, at: TimeInterval)] = [:]
    private var inflight = Set<Int64>()
    private var pushWork: DispatchWorkItem?
    private var lastPushed: Data?
    private let queue = DispatchQueue(label: "phantom.sync")
    private init() {}

    /// Call once with the account's own Telegram id (the PeerInfo screen does).
    public func start(accountId: Int64) {
        self.lock.lock()
        let first = self.observer == nil
        self.accountId = accountId
        self.lock.unlock()
        guard first else { return }
        self.observer = NotificationCenter.default.addObserver(forName: PhantomStore.didChangeNotification, object: nil, queue: nil) { [weak self] _ in
            self?.schedulePush()
        }
        self.schedulePush()
    }

    private func ownLookBody() -> [String: Any] {
        var items: [[String: Any]] = []
        for gift in PhantomStore.shared.visualGifts {
            guard let link = gift.link, let last = link.split(separator: "/").last, let slug = PhantomStore.nftSlug(from: String(last)) else { continue }
            items.append(["slug": slug, "pin": gift.isPinned, "worn": gift.isWorn])
        }
        return ["nft": items, "badge": ""]
    }

    private func post(_ path: String, _ body: [String: Any], completion: @escaping ([String: Any]?) -> Void) {
        guard let base = self.baseURL(), self.isActive() else { completion(nil); return }
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: request) { data, _, _ in
            completion(data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        }.resume()
    }

    private func schedulePush() {
        self.lock.lock()
        self.pushWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.push() }
        self.pushWork = work
        self.lock.unlock()
        self.queue.asyncAfter(deadline: .now() + 3.0, execute: work)   // debounce: wait for the user to stop tapping
    }

    private func push() {
        self.lock.lock()
        let account = self.accountId
        self.lock.unlock()
        guard let account, self.isActive(), self.baseURL() != nil else { return }
        let look = self.ownLookBody()
        guard let encoded = try? JSONSerialization.data(withJSONObject: look, options: [.sortedKeys]) else { return }
        self.lock.lock()
        let unchanged = self.lastPushed == encoded
        self.lock.unlock()
        if unchanged { return }
        self.post("/v1/look/put", ["device_id": self.deviceId(), "tg_id": account, "look": look]) { [weak self] reply in
            guard let self, reply?["ok"] as? Bool == true else { return }
            self.lock.lock(); self.lastPushed = encoded; self.lock.unlock()
        }
    }

    /// The cached look of another PHANTOM user (nil if unknown, not a PHANTOM user, or not fetched yet).
    public func look(for peerId: Int64) -> Look? {
        self.lock.lock(); defer { self.lock.unlock() }
        return self.looks[peerId]?.look
    }

    /// Starts a fetch for peers whose cached look is older than two minutes. Screens refresh through PhantomStore.notifyChanged().
    public func request(peerIds: [Int64]) {
        guard self.isActive(), self.baseURL() != nil else { return }
        let now = Date().timeIntervalSince1970
        self.lock.lock()
        let own = self.accountId
        let wanted = peerIds.filter { $0 != own && $0 > 0 && !self.inflight.contains($0) && (self.looks[$0].map { now - $0.at > 120 } ?? true) }
        wanted.forEach { self.inflight.insert($0) }
        self.lock.unlock()
        guard !wanted.isEmpty else { return }
        let ids = Array(wanted.prefix(40))
        self.post("/v1/look/get", ["device_id": self.deviceId(), "ids": ids]) { [weak self] reply in
            guard let self else { return }
            let parsed = (reply?["looks"] as? [String: Any]) ?? [:]
            let ok = reply?["ok"] as? Bool == true
            self.lock.lock()
            for id in ids {
                self.inflight.remove(id)
                guard ok else { self.looks[id] = (nil, now); continue }
                var look: Look?
                if let raw = parsed[String(id)] as? [String: Any] {
                    let items = (raw["nft"] as? [[String: Any]] ?? []).compactMap { item -> Look.Item? in
                        guard let slug = item["slug"] as? String, PhantomStore.nftSlug(from: slug) != nil else { return nil }
                        return Look.Item(slug: slug, pin: item["pin"] as? Bool == true, worn: item["worn"] as? Bool == true)
                    }
                    look = Look(nft: items, badge: (raw["badge"] as? String) ?? "")
                }
                self.looks[id] = (look, now)
            }
            self.lock.unlock()
            DispatchQueue.main.async { PhantomStore.shared.notifyChanged() }
        }
    }
}
