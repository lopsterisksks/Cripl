import Foundation
import UIKit
import TelegramCore

/// Pictures for gifts that were added by link / slug. The picture is the public preview that Telegram's own
/// collectible gift page shows (nft.fragment.com/gift/<slug>.medium.jpg). It is downloaded once, kept in the
/// caches folder and only drawn inside PHANTOM. If the download fails the gift keeps its drawn placeholder tile.
public final class PhantomGiftArt {
    public static let shared = PhantomGiftArt()
    private let memory = NSCache<NSString, UIImage>()
    private let lock = NSLock()
    private var inflight = Set<String>()
    private var failedAt: [String: TimeInterval] = [:]
    private init() {}

    /// "https://t.me/nft/PlushPepe-49" -> "plushpepe-49". Only this strict shape is ever put into a request.
    public static func slug(of gift: PhantomGift) -> String? {
        guard let link = gift.link, let last = link.split(separator: "/").last else { return nil }
        let value = String(last).lowercased()
        return value.range(of: "^[a-z0-9]+-[0-9]+$", options: .regularExpression) != nil ? value : nil
    }

    private func directory() -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("phantom-gifts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func cached(slug: String) -> UIImage? {
        if let image = self.memory.object(forKey: slug as NSString) { return image }
        guard let dir = self.directory(),
              let data = try? Data(contentsOf: dir.appendingPathComponent(slug + ".jpg")),
              let image = UIImage(data: data) else { return nil }
        self.memory.setObject(image, forKey: slug as NSString)
        return image
    }

    /// The picture if it is already on the device; otherwise starts the download (the screens refresh when it arrives).
    public func art(for gift: PhantomGift) -> UIImage? {
        guard let slug = PhantomGiftArt.slug(of: gift) else { return nil }
        if let image = self.cached(slug: slug) { return image }
        self.fetch(slug: slug)
        return nil
    }

    private func fetch(slug: String) {
        let now = Date().timeIntervalSince1970
        self.lock.lock()
        let recentlyFailed = (self.failedAt[slug].map { now - $0 < 600 }) ?? false
        if self.inflight.contains(slug) || recentlyFailed { self.lock.unlock(); return }
        self.inflight.insert(slug)
        self.lock.unlock()
        guard let url = URL(string: "https://nft.fragment.com/gift/" + slug + ".medium.jpg") else {
            self.lock.lock(); self.inflight.remove(slug); self.lock.unlock()
            return
        }
        let request = URLRequest(url: url, timeoutInterval: 20)
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let self = self else { return }
            var ok = false
            if let data = data, (response as? HTTPURLResponse)?.statusCode == 200, data.count < 4_000_000, let image = UIImage(data: data) {
                ok = true
                self.memory.setObject(image, forKey: slug as NSString)
                if let dir = self.directory() { try? data.write(to: dir.appendingPathComponent(slug + ".jpg"), options: .atomic) }
            }
            self.lock.lock()
            self.inflight.remove(slug)
            if !ok { self.failedAt[slug] = Date().timeIntervalSince1970 }
            self.lock.unlock()
            if ok { DispatchQueue.main.async { PhantomStore.shared.notifyChanged() } }
        }.resume()
    }
}

/// Square gift picture with rounded corners: the real preview when it is available, otherwise a gradient tile with a symbol.
public func phantomGiftImage(_ gift: PhantomGift, side: CGFloat) -> UIImage {
    let size = CGSize(width: side, height: side)
    let art = PhantomGiftArt.shared.art(for: gift)
    return UIGraphicsImageRenderer(size: size).image { renderer in
        let cg = renderer.cgContext
        let rect = CGRect(origin: .zero, size: size)
        cg.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: side * 0.24).addClip()
        if let art = art {
            let scale = max(side / art.size.width, side / art.size.height)
            let w = art.size.width * scale
            let h = art.size.height * scale
            art.draw(in: CGRect(x: (side - w) / 2.0, y: (side - h) / 2.0, width: w, height: h))
        } else {
            let colors = PhantomLook.rarityColors(gift.rarity)
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [colors.0.cgColor, colors.1.cgColor] as CFArray, locations: [0.0, 1.0]) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: 0.0, y: 0.0), end: CGPoint(x: side, y: side), options: [])
            }
            let config = UIImage.SymbolConfiguration(pointSize: side * 0.5, weight: .medium)
            if let symbol = UIImage(systemName: gift.symbol, withConfiguration: config)?.withTintColor(.white, renderingMode: .alwaysOriginal) {
                let s = symbol.size
                symbol.draw(in: CGRect(x: (side - s.width) / 2.0, y: (side - s.height) / 2.0, width: s.width, height: s.height))
            }
        }
        cg.restoreGState()
    }
}

/// List icon for a gift id (used by the "My gifts" page).
public func phantomGiftIcon(giftId: String) -> UIImage? {
    guard let gift = PhantomStore.shared.visualGifts.first(where: { $0.id == giftId }) else { return nil }
    return phantomGiftImage(gift, side: 36.0)
}
