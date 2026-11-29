// PhantomLicense.swift — client side of the license check (lives in SettingsUI).
// Works WITHOUT a server: keys are signed offline (make_key.py / the GitHub bot) and checked against the public key;
// bans and revoked keys come from a signed list in a public GitHub repo (revoked.json) that contains only hashes.
// NOT compiled here: no Xcode/Bazel in my sandbox. Review before building.
import Foundation
import CryptoKit
import Security
import TelegramCore

public enum PhantomAccess: Equatable {
    case active(plan: String, expires: Date)
    case locked(reason: String)
}

public final class PhantomLicense {
    public static let shared = PhantomLicense()

    // 1) your server (HTTPS only; leave the placeholder host to use the no-server mode)   2) PUBLIC_KEY_B64 printed by gen_keys.py
    private let baseURL = URL(string: "https://visuals.alwaysdata.net")!
    /// Remote revoke / ban list, hosted for free in a public GitHub repo (see ИНСТРУКЦИЯ.md). Replace YOUR_GITHUB_NAME.
    private let revocationURL = URL(string: "https://raw.githubusercontent.com/YOUR_GITHUB_NAME/phantom-rev/main/revoked.json")!
    private var revocationConfigured: Bool { return !revocationURL.absoluteString.contains("YOUR_GITHUB_NAME") }
    /// If the list could not be refreshed for this long, access pauses until the device goes online again.
    private let maxStaleSeconds = 14 * 24 * 3600
    private let publicKeyB64 = "gEsRNiHjcHFdGAzHdFmwPcIZMZpEvdMKVcBAFjsKWDo="

    private let service = "app.phantom.license"
    private let lock = NSLock()

    // MARK: Keychain (survives reinstall, so the device id and trial can't be reset by deleting the app)
    private func keychainRead(_ key: String) -> (status: OSStatus, data: Data?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: key, kSecReturnData as String: true]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        return (status, status == errSecSuccess ? out as? Data : nil)
    }
    private func keychainGet(_ key: String) -> Data? { return keychainRead(key).data }
    private func keychainString(_ key: String) -> String? { return keychainGet(key).flatMap { String(data: $0, encoding: .utf8) } }
    private func keychainInt(_ key: String) -> Int? { return keychainString(key).flatMap { Int($0) } }

    @discardableResult
    private func keychainSet(_ key: String, _ data: Data) -> Bool {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: key]
        var status = SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = base
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(add as CFDictionary, nil)
        }
        return status == errSecSuccess
    }
    private func keychainDelete(_ key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
    }

    // MARK: Device id (created once; a failed Keychain read never silently creates a new identity)
    private let idLock = NSLock()
    private var cachedDeviceId: String?
    private lazy var temporaryDeviceId: String = UUID().uuidString

    public var deviceId: String {
        idLock.lock(); defer { idLock.unlock() }
        if let cached = cachedDeviceId { return cached }
        let r = keychainRead("did")
        if r.status == errSecSuccess, let d = r.data, let s = String(data: d, encoding: .utf8), !s.isEmpty {
            cachedDeviceId = s
            return s
        }
        if r.status == errSecItemNotFound {
            let s = UUID().uuidString
            // Only remember the id if the Keychain really stored it; otherwise every launch would be a "new phone".
            if keychainSet("did", Data(s.utf8)) {
                cachedDeviceId = s
                return s
            }
            return temporaryDeviceId
        }
        // Keychain is temporarily unavailable (for example the phone was just restarted and not unlocked yet).
        // Use a temporary id WITHOUT saving it and try the Keychain again next time.
        return temporaryDeviceId
    }

    private func same(_ a: String, _ b: String) -> Bool { return a.caseInsensitiveCompare(b) == .orderedSame }

    // MARK: "last seen" clock (clock rollback guard). Kept in memory, written to the Keychain at most once a minute.
    private let seenLock = NSLock()
    private var seenMemory: Int?
    private var seenPersisted: Int = 0

    private func readSeen() -> Int {
        seenLock.lock(); defer { seenLock.unlock() }
        if let m = seenMemory { return m }
        let v = keychainInt("seen") ?? 0
        seenMemory = v
        seenPersisted = v
        return v
    }
    private func writeSeen(_ now: Int) {
        let current = readSeen()
        seenLock.lock(); defer { seenLock.unlock() }
        let value = max(now, current)
        seenMemory = value
        if value - seenPersisted >= 60 {
            keychainSet("seen", Data(String(value).utf8))
            seenPersisted = value
        }
    }

    // MARK: Token verification (server mode: signature + device + nonce + expiry + clock rollback guard)
    private func b64uDecode(_ s: String) -> Data? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t)
    }

    private struct Payload: Decodable {
        let did: String; let plan: String; let exp: Int; let iat: Int; let tok_exp: Int; let nonce: String
    }

    private func verify(token: String, nonce: String?) -> Payload? {
        let parts = token.split(separator: ".").map(String.init)
        guard parts.count == 2, let body = b64uDecode(parts[0]), let sig = b64uDecode(parts[1]),
              let pubRaw = Data(base64Encoded: publicKeyB64),
              let pub = try? Curve25519.Signing.PublicKey(rawRepresentation: pubRaw),
              pub.isValidSignature(sig, for: body),
              let p = try? JSONDecoder().decode(Payload.self, from: body),
              same(p.did, deviceId) else { return nil }
        if let nonce = nonce, p.nonce != nonce { return nil }          // replayed response
        return p
    }

    private func accessFrom(_ p: Payload) -> PhantomAccess {
        let now = Int(Date().timeIntervalSince1970)
        let lastSeen = readSeen()
        if now < lastSeen - 300 { return .locked(reason: "clock") }     // clock was rolled back
        if now > p.tok_exp || now > p.exp { return .locked(reason: "expired") }
        writeSeen(now)
        return .active(plan: p.plan, expires: Date(timeIntervalSince1970: TimeInterval(p.exp)))
    }

    // MARK: No-server mode
    // While `baseURL` still points at the placeholder host, nothing goes over the network:
    //  - keys are signed offline ("PH1-<body>.<signature>") and checked here against the public key;
    //  - the 24-hour trial starts from a Keychain timestamp (survives reinstall).
    // New keys carry `days` (length) and `rb` (must be activated before this time); the countdown starts when the
    // key is activated on the phone. Old keys with a fixed `exp` still work. A key can be bound to a device id.
    public var isOfflineMode: Bool { return baseURL.host == "license.example.com" }
    private let trialSeconds = 24 * 3600

    private struct OfflineKey: Decodable { let plan: String; let exp: Int?; let days: Int?; let rb: Int?; let did: String?; let kid: String? }

    private func verifyOffline(key: String) -> OfflineKey? {
        var k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard k.hasPrefix("PH1-") else { return nil }
        k.removeFirst(4)
        let parts = k.split(separator: ".").map(String.init)
        guard parts.count == 2, let body = b64uDecode(parts[0]), let sig = b64uDecode(parts[1]),
              let pubRaw = Data(base64Encoded: publicKeyB64),
              let pub = try? Curve25519.Signing.PublicKey(rawRepresentation: pubRaw),
              pub.isValidSignature(sig, for: body),
              let p = try? JSONDecoder().decode(OfflineKey.self, from: body) else { return nil }
        if let did = p.did, !did.isEmpty, !same(did, deviceId) { return nil }
        return p
    }

    private func activationKey(_ kid: String) -> String { return "act:" + kid.lowercased() }

    /// When the key runs out: fixed `exp` (old keys) or activation time + `days` (new keys). nil = not activated.
    private func offlineExpiry(_ p: OfflineKey) -> Int? {
        if let exp = p.exp { return exp }
        guard let days = p.days, days > 0, days <= 3650, let kid = p.kid, !kid.isEmpty,
              let act = keychainInt(activationKey(kid)) else { return nil }
        return act + days * 86400
    }

    // MARK: Remote revoke / ban (signed list, no server)
    // The public file holds NO device ids, kids or reasons: only SHA-256 hashes ("h") and reasons encrypted with a key
    // that is derived from the affected id itself ("r"), so only that device/key can read its own reason.
    private struct RevEntry: Codable { var h: String; var r: String? }
    private struct RevocationList: Codable { var iat: Int; var keys: [RevEntry]; var devices: [RevEntry] }

    /// kind: "dev" or "key". First 16 bytes of SHA-256("phantom-<kind>:<id lowercased>") as hex (same as the bot).
    private func revHash(_ kind: String, _ id: String) -> String {
        let digest = SHA256.hash(data: Data(("phantom-" + kind + ":" + id.lowercased()).utf8))
        return digest.prefix(16).map { String(format: "%02hhx", $0) }.joined()
    }

    private func revEntry(_ list: [RevEntry], kind: String, id: String) -> RevEntry? {
        let h = revHash(kind, id)
        return list.first(where: { $0.h == h })
    }

    /// AES-GCM, key = SHA-256("phantom-reason-<kind>:<id lowercased>"), data = nonce(12) + ciphertext + tag(16).
    private func revReason(_ e: RevEntry, kind: String, id: String) -> String {
        guard let r = e.r, let data = b64uDecode(r) else { return "" }
        let keyBytes = SHA256.hash(data: Data(("phantom-reason-" + kind + ":" + id.lowercased()).utf8))
        let key = SymmetricKey(data: Data(keyBytes))
        guard let box = try? AES.GCM.SealedBox(combined: data), let plain = try? AES.GCM.open(box, using: key) else { return "" }
        return String(data: plain, encoding: .utf8) ?? ""
    }

    private func loadRevocations() -> RevocationList {
        if let d = keychainGet("revoked"), let r = try? JSONDecoder().decode(RevocationList.self, from: d) { return r }
        return RevocationList(iat: 0, keys: [], devices: [])
    }

    private func stateBlock() -> String? {
        guard revocationConfigured else { return nil }
        let now = Int(Date().timeIntervalSince1970)
        let me = deviceId
        if let e = revEntry(loadRevocations().devices, kind: "dev", id: me) { return "banned:" + revReason(e, kind: "dev", id: me) }
        var last = keychainInt("revfetch")
        if last == nil { keychainSet("revfetch", Data(String(now).utf8)); last = now }
        if now - (last ?? now) > maxStaleSeconds { return "need_online" }
        return nil
    }

    private func isKeyRevoked(_ kid: String?) -> Bool {
        guard let kid = kid, !kid.isEmpty else { return false }
        return revEntry(loadRevocations().keys, kind: "key", id: kid) != nil
    }

    /// "revoked:<reason>" if the key stored on this device has been revoked.
    private func storedKeyRevocation() -> String? {
        guard let s = keychainString("okey"), let p = verifyOffline(key: s),
              let kid = p.kid, let e = revEntry(loadRevocations().keys, kind: "key", id: kid) else { return nil }
        return "revoked:" + revReason(e, kind: "key", id: kid)
    }

    private var lastRefreshAttempt: TimeInterval = 0
    private let refreshLock = NSLock()

    /// Downloads the signed list. Only a list signed by YOUR key and newer than the stored one is accepted.
    public func refreshRevocations(force: Bool = false, completion: (() -> Void)? = nil) {
        guard revocationConfigured else { completion?(); return }
        let nowT = Date().timeIntervalSince1970
        self.refreshLock.lock()
        if !force && nowT - lastRefreshAttempt < 3600 { self.refreshLock.unlock(); completion?(); return }
        lastRefreshAttempt = nowT
        self.refreshLock.unlock()
        var req = URLRequest(url: revocationURL, timeoutInterval: 15)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            guard let self = self else { return }
            defer { DispatchQueue.main.async { self.syncStoreUnlock(); completion?() } }
            guard let data = data, (response as? HTTPURLResponse)?.statusCode == 200,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String],
                  let payload = obj["payload"].flatMap({ self.b64uDecode($0) }),
                  let sig = obj["sig"].flatMap({ self.b64uDecode($0) }),
                  let pubRaw = Data(base64Encoded: self.publicKeyB64),
                  let pub = try? Curve25519.Signing.PublicKey(rawRepresentation: pubRaw),
                  pub.isValidSignature(sig, for: payload),
                  let list = try? JSONDecoder().decode(RevocationList.self, from: payload) else { return }
            self.lock.lock(); defer { self.lock.unlock() }
            if list.iat < self.loadRevocations().iat { return }           // older list: ignore
            if let enc = try? JSONEncoder().encode(list) { self.keychainSet("revoked", enc) }
            self.keychainSet("revfetch", Data(String(Int(Date().timeIntervalSince1970)).utf8))
        }.resume()
    }

    /// Cheap: first applies the stored license to PhantomStore right away (the unlock is memory-only and starts locked
    /// after every launch), then refreshes the ban list at most once an hour.
    /// Server address for PHANTOM-to-PHANTOM looks; nil in the no-server mode (then nothing is shared, everything stays on this phone).
    public var syncBaseURL: URL? { return isOfflineMode ? nil : baseURL }

    private func configureSync() {
        PhantomSync.shared.baseURL = { [weak self] in self?.syncBaseURL }
        PhantomSync.shared.deviceId = { [weak self] in self?.deviceId ?? "" }
        PhantomSync.shared.isActive = { [weak self] in self?.isActive ?? false }
    }

    public func refreshIfNeeded() {
        self.configureSync()
        self.syncStoreUnlock()
        refreshRevocations(force: false, completion: nil)
    }

    /// Copies the result into PhantomStore so avatar/profile drawing (other modules) follows license, ban and expiry.
    /// The value only lives in memory; it is never written to UserDefaults.
    public func syncStoreUnlock() {
        let target: TimeInterval
        if case let .active(_, expires) = self.access { target = expires.timeIntervalSince1970 } else { target = 0 }
        if PhantomStore.shared.unlockedUntil != target { PhantomStore.shared.unlockedUntil = target }
    }

    private func offlineAccess() -> PhantomAccess? {
        let now = Int(Date().timeIntervalSince1970)
        let lastSeen = readSeen()
        if now < lastSeen - 300 { return .locked(reason: "clock") }
        var best: (String, Int)?
        if let s = keychainString("okey"), let p = verifyOffline(key: s), let exp = offlineExpiry(p), now <= exp, !isKeyRevoked(p.kid) {
            best = (p.plan, exp)
        }
        if let s = keychainString("trial"), let start = Int(s), now < start + trialSeconds {
            if best == nil || best!.1 < start + trialSeconds { best = ("trial", start + trialSeconds) }
        }
        guard let b = best else { return nil }
        writeSeen(now)
        return .active(plan: b.0, expires: Date(timeIntervalSince1970: TimeInterval(b.1)))
    }

    /// Cheap, offline: call this from every gated feature.
    public var access: PhantomAccess {
        lock.lock(); defer { lock.unlock() }
        if let reason = stateBlock() { return .locked(reason: reason) }
        if let s = keychainString("token"), let p = verify(token: s, nonce: nil) {
            let a = accessFrom(p)
            if case .active = a { return a }
        }
        if let a = offlineAccess() { return a }
        if let r = storedKeyRevocation() { return .locked(reason: r) }
        return .locked(reason: "no_license")
    }
    public var isActive: Bool { if case .active = access { return true } else { return false } }

    // MARK: Owner profile
    /// The owner's Telegram id, @username and name. They travel with every license request, so the admin's /devices list can show who owns a device.
    private let profileLock = NSLock()
    private var profile: [String: String] = [:]

    public func setProfile(tgId: Int64, username: String?, name: String?) {
        let fresh = ["tg_id": String(tgId), "username": username ?? "", "name": name ?? ""]
        profileLock.lock(); let changed = profile != fresh; profile = fresh; profileLock.unlock()
        if changed, !isOfflineMode, isActive { perform(.check) { _ in } }
    }

    // MARK: Network
    public enum Call { case activate(key: String), trial, check }

    /// Errors for which the server really says "no". Anything else (rate limit, server hiccup) must not log the user out.
    private let definitiveErrors: Set<String> = ["no_license", "banned", "bound_to_other_device", "revoked", "invalid_key", "trial_used"]

    /// The free trial is switched off. Set to true to turn it back on (also set PHANTOM_ENABLE_TRIAL=1 on the server).
    private let trialEnabled = false

    public func perform(_ call: Call, completion: @escaping (PhantomAccess) -> Void) {
        if case .trial = call, !trialEnabled { DispatchQueue.main.async { completion(.locked(reason: "trial_used")) }; return }
        if isOfflineMode {
            switch call {
            case .activate(let key):
                let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let p = verifyOffline(key: clean) else { completion(.locked(reason: "invalid_key")); return }
                let now = Int(Date().timeIntervalSince1970)
                if p.exp == nil {
                    // new-style key: must have a kid, a sane length, and be activated before its `rb` deadline
                    guard let kid = p.kid, !kid.isEmpty, let days = p.days, days > 0, days <= 3650 else { completion(.locked(reason: "invalid_key")); return }
                    if isKeyRevoked(kid) { completion(.locked(reason: "revoked:" + (revEntry(loadRevocations().keys, kind: "key", id: kid).map { revReason($0, kind: "key", id: kid) } ?? ""))); return }
                    if keychainInt(activationKey(kid)) == nil {
                        guard let rb = p.rb, now <= rb else { completion(.locked(reason: "expired")); return }
                        keychainSet(activationKey(kid), Data(String(now).utf8))
                    }
                } else if let exp = p.exp, exp <= now {
                    completion(.locked(reason: "expired")); return
                }
                keychainSet("okey", Data(clean.utf8))
            case .trial:
                if keychainGet("trial") != nil, offlineAccess() == nil { completion(.locked(reason: "trial_used")); return }
                if keychainGet("trial") == nil { keychainSet("trial", Data(String(Int(Date().timeIntervalSince1970)).utf8)) }
            case .check:
                self.refreshRevocations(force: true, completion: { completion(self.access) })
                return
            }
            let result = self.access
            DispatchQueue.main.async { completion(result) }
            return
        }
        let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        var path = "/v1/check"; var body: [String: String] = ["device_id": deviceId, "nonce": nonce]
        profileLock.lock(); body.merge(profile) { current, _ in current }; profileLock.unlock()
        switch call {
        case .activate(let key): path = "/v1/activate"; body["key"] = key
        case .trial: path = "/v1/trial"
        case .check: break
        }
        var req = URLRequest(url: baseURL.appendingPathComponent(path), timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self = self else { return }
            guard let data = data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                // offline: keep working on the stored token until it expires
                DispatchQueue.main.async { completion(self.access) }; return
            }
            if obj["ok"] as? Bool == true, let token = obj["token"] as? String,
               let p = self.verify(token: token, nonce: nonce) {
                self.keychainSet("token", Data(token.utf8))
                DispatchQueue.main.async { completion(self.accessFrom(p)) }
            } else if let error = obj["error"] as? String, self.definitiveErrors.contains(error) {
                // the server really said no (revoked / banned / no license): drop the stored token right away
                self.keychainDelete("token")
                DispatchQueue.main.async { completion(.locked(reason: error)) }
            } else {
                // rate limit, bad request, server hiccup or an unverifiable reply: do NOT log the user out
                DispatchQueue.main.async { completion(self.access) }
            }
        }.resume()
    }
}
