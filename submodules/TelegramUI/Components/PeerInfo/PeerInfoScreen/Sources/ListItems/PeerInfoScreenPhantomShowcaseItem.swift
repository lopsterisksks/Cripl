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
    let openGifts: () -> Void
    let openPlayer: () -> Void

    init(id: AnyHashable, gifts: [PhantomGift], trackURL: String, spin: Bool, openGifts: @escaping () -> Void, openPlayer: @escaping () -> Void) {
        self.id = id
        self.gifts = gifts
        self.trackURL = trackURL
        self.spin = spin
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
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped(_:))))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let y = recognizer.location(in: self).y
        if self.hasVinyl && y >= self.vinylTop {
            self.onPlayer?()
        } else if y < self.giftsBottom {
            self.onGifts?()
        }
    }

    func update(item: PeerInfoScreenPhantomShowcaseItem, width: CGFloat, sideInset: CGFloat, theme: PresentationTheme) -> CGFloat {
        self.onGifts = item.openGifts
        self.onPlayer = item.openPlayer

        let primary = theme.list.itemPrimaryTextColor
        let secondary = theme.list.itemSecondaryTextColor
        let accent = theme.list.itemAccentColor
        var y: CGFloat = 0.0

        for view in self.tileViews {
            view.removeFromSuperview()
        }
        self.tileViews.removeAll()

        if !item.gifts.isEmpty {
            y += 12.0
            self.giftsHeader.isHidden = true

            let tile: CGFloat = 60.0
            let gap: CGFloat = 12.0
            let maxCount = max(1, Int((width - sideInset * 2.0 + gap) / (tile + gap)))
            var x = sideInset
            for gift in item.gifts.prefix(maxCount) {
                let holder = UIView(frame: CGRect(x: x, y: y, width: tile, height: tile + 20.0))
                let image = UIImageView(image: phantomGiftImage(gift, side: tile))
                image.frame = CGRect(x: 0.0, y: 0.0, width: tile, height: tile)
                if gift.isWorn {
                    image.layer.cornerRadius = tile * 0.24
                    image.layer.borderWidth = 2.0
                    image.layer.borderColor = accent.cgColor
                }
                holder.addSubview(image)
                if gift.isPinned {
                    let pin = UIImageView(image: UIImage(systemName: "pin.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal))
                    pin.frame = CGRect(x: tile - 18.0, y: 4.0, width: 14.0, height: 14.0)
                    holder.addSubview(pin)
                }
                let name = UILabel(frame: CGRect(x: -4.0, y: tile + 3.0, width: tile + 8.0, height: 14.0))
                name.text = gift.title
                name.font = UIFont.systemFont(ofSize: 10.0)
                name.textColor = secondary
                name.textAlignment = .center
                name.lineBreakMode = .byTruncatingTail
                holder.addSubview(name)
                self.addSubview(holder)
                self.tileViews.append(holder)
                x += tile + gap
            }
            y += tile + 20.0 + 6.0
        } else {
            self.giftsHeader.isHidden = true
        }
        self.giftsBottom = y

        if !item.trackURL.isEmpty {
            self.hasVinyl = true
            self.vinylTop = y
            self.vinyl.isHidden = false
            self.vinyl.frame = CGRect(x: sideInset, y: y + 8.0, width: 60.0, height: 60.0)
            self.vinyl.setSpinning(item.spin)
            self.trackTitle.isHidden = false
            self.trackTitle.text = "SoundCloud"
            self.trackTitle.font = UIFont.systemFont(ofSize: 16.0, weight: .medium)
            self.trackTitle.textColor = primary
            self.trackTitle.frame = CGRect(x: sideInset + 74.0, y: y + 28.0, width: max(0.0, width - sideInset * 2.0 - 74.0), height: 20.0)
            self.trackSubtitle.isHidden = true
            y += 76.0
        } else {
            self.hasVinyl = false
            self.vinyl.stop()
            self.vinyl.isHidden = true
            self.trackTitle.isHidden = true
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
