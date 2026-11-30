import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import AccountContext
import TelegramCore
import SettingsUI

/// PHANTOM block on the account's own profile: the worn / pinned gifts as picture tiles and a spinning SoundCloud vinyl.
/// Everything here is local and visual; no Telegram data is changed.
final class PeerInfoScreenPhantomShowcaseItem: PeerInfoScreenItem {
    let id: AnyHashable
    let gifts: [PhantomGift]
    let trackURL: String
    let spin: Bool
    let starsText: String
    let tonText: String
    let openCard: () -> Void
    let openGifts: () -> Void
    let openPlayer: () -> Void

    init(id: AnyHashable, gifts: [PhantomGift], trackURL: String, spin: Bool, starsText: String, tonText: String, openCard: @escaping () -> Void, openGifts: @escaping () -> Void, openPlayer: @escaping () -> Void) {
        self.id = id
        self.gifts = gifts
        self.trackURL = trackURL
        self.spin = spin
        self.starsText = starsText
        self.tonText = tonText
        self.openCard = openCard
        self.openGifts = openGifts
        self.openPlayer = openPlayer
    }

    func node() -> PeerInfoScreenItemNode {
        return PeerInfoScreenPhantomShowcaseItemNode()
    }
}

private final class PhantomShowcaseView: UIView {
    private let giftsHeader = UILabel()
    private var tileViews: [UIView] = []
    private let vinyl = PhantomVinylView()
    private let trackTitle = UILabel()
    private let trackSubtitle = UILabel()
    private let playButton = UIImageView()
    private var spinAllowed = true

    private var pillViews: [UIView] = []
    private var cardPreview: UIView?
    private var onCard: (() -> Void)?
    private var pillsBottom: CGFloat = 0.0
    private var onGifts: (() -> Void)?
    private var onPlayer: (() -> Void)?
    private var giftsBottom: CGFloat = 0.0
    private var vinylTop: CGFloat = 0.0
    private var hasVinyl = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addSubview(self.giftsHeader)
        self.addSubview(self.vinyl)
        self.addSubview(self.trackTitle)
        self.addSubview(self.trackSubtitle)
        self.playButton.contentMode = .center
        self.addSubview(self.playButton)
        NotificationCenter.default.addObserver(self, selector: #selector(self.playerChanged), name: PhantomInlinePlayer.didChange, object: nil)
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped(_:))))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func playerChanged() {
        let playing = PhantomInlinePlayer.shared.isPlaying
        self.vinyl.setSpinning(self.spinAllowed && playing)
        self.playButton.image = UIImage(systemName: playing ? "pause.circle.fill" : "play.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34.0))
        if !self.trackTitle.isHidden {
            self.trackTitle.text = PhantomInlinePlayer.shared.title
        }
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let y = recognizer.location(in: self).y
        if y < self.pillsBottom {
            self.onCard?()
        } else if self.hasVinyl && y >= self.vinylTop {
            PhantomInlinePlayer.shared.toggle()
        } else if y < self.giftsBottom {
            self.onGifts?()
        }
    }

    func update(item: PeerInfoScreenPhantomShowcaseItem, width: CGFloat, sideInset: CGFloat, theme: PresentationTheme) -> CGFloat {
        self.onGifts = item.openGifts
        self.onCard = item.openCard
        self.onPlayer = item.openPlayer

        let primary = theme.list.itemPrimaryTextColor
        let secondary = theme.list.itemSecondaryTextColor
        let accent = theme.list.itemAccentColor
        var y: CGFloat = 0.0

        for view in self.pillViews {
            view.removeFromSuperview()
        }
        self.pillViews.removeAll()
        // Balance plaques (Stars, TON) and the card plaque. Local and visual only; tapping opens the GRAM card.
        y += 12.0
        var px = sideInset
        for (text, color) in [("⭐ " + item.starsText, UIColor(red: 1.0, green: 0.72, blue: 0.1, alpha: 1.0)), ("💎 " + item.tonText, UIColor(red: 0.0, green: 0.6, blue: 0.95, alpha: 1.0)), ("💳 " + (Locale.preferredLanguages.first?.hasPrefix("ru") ?? false ? "Карточка" : "Card"), accent)] {
            let label = UILabel()
            label.text = text
            label.font = UIFont.systemFont(ofSize: 14.0, weight: .semibold)
            label.textColor = color
            label.textAlignment = .center
            label.sizeToFit()
            let w = min(label.bounds.width + 20.0, max(60.0, width - sideInset - px))
            let pill = UIView(frame: CGRect(x: px, y: y, width: w, height: 30.0))
            pill.backgroundColor = color.withAlphaComponent(0.15)
            pill.layer.cornerRadius = 15.0
            label.frame = CGRect(x: 0.0, y: 0.0, width: w, height: 30.0)
            label.lineBreakMode = .byTruncatingTail
            pill.addSubview(label)
            self.addSubview(pill)
            self.pillViews.append(pill)
            px += w + 8.0
        }
        y += 30.0 + 10.0
        self.cardPreview?.removeFromSuperview()
        let preview = phantomCardPreviewView(width: max(0.0, width - sideInset * 2.0))
        preview.frame.origin = CGPoint(x: sideInset, y: y)
        self.addSubview(preview)
        self.cardPreview = preview
        y += preview.frame.height + 6.0
        self.pillsBottom = y

        for view in self.tileViews {
            view.removeFromSuperview()
        }
        self.tileViews.removeAll()

        if !item.gifts.isEmpty {
            y += 12.0
            self.giftsHeader.isHidden = true

            let gap: CGFloat = 10.0
            let columns = max(2, Int((width - sideInset * 2.0 + gap) / (80.0 + gap)))
            let tile: CGFloat = floor((width - sideInset * 2.0 - gap * CGFloat(columns - 1)) / CGFloat(columns))
            var column = 0
            var x = sideInset
            for gift in item.gifts.prefix(24) {
                let holder = UIView(frame: CGRect(x: x, y: y, width: tile, height: tile + 20.0))
                let image = UIImageView(image: phantomGiftImage(gift, side: tile))
                image.frame = CGRect(x: 0.0, y: 0.0, width: tile, height: tile)
                image.layer.cornerRadius = tile * 0.16
                image.clipsToBounds = true
                if gift.isWorn {
                    image.layer.borderWidth = 2.0
                    image.layer.borderColor = accent.cgColor
                }
                holder.addSubview(image)
                if gift.isPinned {
                    let pin = UIImageView(image: UIImage(systemName: "pin.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal))
                    pin.frame = CGRect(x: tile - 18.0, y: 4.0, width: 14.0, height: 14.0)
                    holder.addSubview(pin)
                }
                let name = UILabel(frame: CGRect(x: 0.0, y: tile + 3.0, width: tile, height: 14.0))
                name.text = gift.title
                name.font = UIFont.systemFont(ofSize: 10.0)
                name.textColor = secondary
                name.textAlignment = .center
                name.lineBreakMode = .byTruncatingTail
                holder.addSubview(name)
                self.addSubview(holder)
                self.tileViews.append(holder)
                column += 1
                if column == columns {
                    column = 0
                    x = sideInset
                    y += tile + 20.0 + 8.0
                } else {
                    x += tile + gap
                }
            }
            if column != 0 {
                y += tile + 20.0 + 8.0
            }
            y += 6.0
        } else {
            self.giftsHeader.isHidden = true
        }
        self.giftsBottom = y

        if !item.trackURL.isEmpty {
            self.hasVinyl = true
            self.vinylTop = y
            self.vinyl.isHidden = false
            self.vinyl.frame = CGRect(x: sideInset, y: y + 8.0, width: 60.0, height: 60.0)
            self.spinAllowed = item.spin
            PhantomInlinePlayer.shared.prepare(trackURL: item.trackURL)
            self.vinyl.setSpinning(item.spin && PhantomInlinePlayer.shared.isPlaying)
            self.trackTitle.isHidden = false
            self.trackTitle.text = PhantomInlinePlayer.shared.title
            self.trackTitle.font = UIFont.systemFont(ofSize: 16.0, weight: .medium)
            self.trackTitle.textColor = primary
            self.trackTitle.lineBreakMode = .byTruncatingTail
            self.trackTitle.frame = CGRect(x: sideInset + 74.0, y: y + 28.0, width: max(0.0, width - sideInset * 2.0 - 74.0 - 48.0), height: 20.0)
            self.playButton.isHidden = false
            self.playButton.tintColor = accent
            self.playButton.image = UIImage(systemName: PhantomInlinePlayer.shared.isPlaying ? "pause.circle.fill" : "play.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34.0))
            self.playButton.frame = CGRect(x: width - sideInset - 40.0, y: y + 22.0, width: 40.0, height: 40.0)
            self.trackSubtitle.isHidden = true
            y += 76.0
        } else {
            self.hasVinyl = false
            self.vinyl.stop()
            self.vinyl.isHidden = true
            self.trackTitle.isHidden = true
            self.playButton.isHidden = true
            self.trackSubtitle.isHidden = true
        }

        return y + 4.0
    }
}

private final class PeerInfoScreenPhantomShowcaseItemNode: PeerInfoScreenItemNode {
    private let content = PhantomShowcaseView()
    private let bottomSeparatorNode: ASDisplayNode

    override init() {
        self.bottomSeparatorNode = ASDisplayNode()
        self.bottomSeparatorNode.isLayerBacked = true

        super.init()

        self.addSubnode(self.bottomSeparatorNode)
    }

    override func update(context: AccountContext, width: CGFloat, safeInsets: UIEdgeInsets, presentationData: PresentationData, item: PeerInfoScreenItem, topItem: PeerInfoScreenItem?, bottomItem: PeerInfoScreenItem?, hasCorners: Bool, transition: ContainedViewLayoutTransition) -> CGFloat {
        guard let item = item as? PeerInfoScreenPhantomShowcaseItem else {
            return 10.0
        }

        if self.content.superview == nil {
            self.view.addSubview(self.content)
        }

        let sideInset: CGFloat = 16.0 + safeInsets.left
        let height = self.content.update(item: item, width: width, sideInset: sideInset, theme: presentationData.theme)
        self.content.frame = CGRect(origin: CGPoint(), size: CGSize(width: width, height: height))

        self.bottomSeparatorNode.backgroundColor = presentationData.theme.list.itemBlocksSeparatorColor
        transition.updateFrame(node: self.bottomSeparatorNode, frame: CGRect(origin: CGPoint(x: sideInset, y: height - UIScreenPixel), size: CGSize(width: width - sideInset, height: UIScreenPixel)))
        transition.updateAlpha(node: self.bottomSeparatorNode, alpha: bottomItem == nil ? 0.0 : 1.0)

        return height
    }
}
