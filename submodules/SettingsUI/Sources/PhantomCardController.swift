import Foundation
import UIKit
import TelegramCore

private let phantomCardBackgrounds: [(ru: String, en: String, top: UIColor, bottom: UIColor)] = [
    ("Phantom", "Phantom", UIColor(red: 0.30, green: 0.22, blue: 0.62, alpha: 1), UIColor(red: 0.07, green: 0.08, blue: 0.16, alpha: 1)),
    ("Океан", "Ocean", UIColor(red: 0.10, green: 0.55, blue: 0.85, alpha: 1), UIColor(red: 0.04, green: 0.16, blue: 0.40, alpha: 1)),
    ("Закат", "Sunset", UIColor(red: 0.98, green: 0.45, blue: 0.30, alpha: 1), UIColor(red: 0.45, green: 0.12, blue: 0.40, alpha: 1)),
    ("Мята", "Mint", UIColor(red: 0.30, green: 0.80, blue: 0.62, alpha: 1), UIColor(red: 0.05, green: 0.32, blue: 0.34, alpha: 1)),
    ("Графит", "Graphite", UIColor(red: 0.32, green: 0.33, blue: 0.38, alpha: 1), UIColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 1)),
    ("Роза", "Rose", UIColor(red: 0.95, green: 0.45, blue: 0.62, alpha: 1), UIColor(red: 0.42, green: 0.10, blue: 0.30, alpha: 1))
]

/// GRAM card editor. Local only: the card is drawn inside PHANTOM and never leaves this device.
/// One finger moves a sticker, two fingers resize and rotate it. "Save" keeps the card, "Cancel" drops the changes.
public final class PhantomCardController: UIViewController, UIGestureRecognizerDelegate {
    private var state: PhantomCardState
    private let cardView = UIView()
    private let gradient = CAGradientLayer()
    private let balanceLabel = UILabel()
    private let titleLabel = UILabel()
    private let cancelButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let hintLabel = UILabel()
    private var actionButtons: [UIButton] = []
    private var stickerViews: [String: UIImageView] = [:]
    private var selectedId: String?
    private var observer: NSObjectProtocol?
    private let stickerSide: CGFloat = 72.0

    private var ru: Bool { return Locale.preferredLanguages.first?.hasPrefix("ru") ?? false }

    public init() {
        self.state = PhantomStore.shared.visualCard
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .fullScreen
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let observer = self.observer { NotificationCenter.default.removeObserver(observer) }
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemGroupedBackground

        self.cancelButton.setTitle(self.ru ? "Отмена" : "Cancel", for: .normal)
        self.cancelButton.addTarget(self, action: #selector(self.cancelTapped), for: .touchUpInside)
        self.saveButton.setTitle(self.ru ? "Сохранить" : "Save", for: .normal)
        self.saveButton.titleLabel?.font = UIFont.systemFont(ofSize: 17.0, weight: .semibold)
        self.saveButton.addTarget(self, action: #selector(self.saveTapped), for: .touchUpInside)
        self.titleLabel.text = self.ru ? "Карточка GRAM" : "GRAM Card"
        self.titleLabel.font = UIFont.systemFont(ofSize: 17.0, weight: .semibold)
        self.titleLabel.textAlignment = .center

        self.cardView.layer.cornerRadius = 18.0
        self.cardView.clipsToBounds = true
        self.cardView.layer.insertSublayer(self.gradient, at: 0)
        self.gradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.gradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.balanceLabel.font = UIFont.systemFont(ofSize: 24.0, weight: .bold)
        self.balanceLabel.textColor = .white
        self.balanceLabel.textAlignment = .center
        self.balanceLabel.adjustsFontSizeToFitWidth = true
        self.cardView.addSubview(self.balanceLabel)
        self.cardView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.cardTapped)))

        self.hintLabel.numberOfLines = 0
        self.hintLabel.font = UIFont.systemFont(ofSize: 13.0)
        self.hintLabel.textColor = .secondaryLabel
        self.hintLabel.text = self.ru
            ? "Фон и наклейки выбираются отдельно. Двигайте наклейку одним пальцем, размер и поворот меняйте двумя. Карточка видна только в PHANTOM."
            : "Background and stickers are chosen separately. Move a sticker with one finger, resize and rotate with two. The card is only visible inside PHANTOM."

        let titles = self.ru ? ["Фон", "Добавить наклейку", "Убрать наклейку", "Сбросить карточку"] : ["Background", "Add Sticker", "Remove Sticker", "Reset Card"]
        for (index, title) in titles.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: 17.0)
            button.backgroundColor = .secondarySystemGroupedBackground
            button.layer.cornerRadius = 12.0
            button.tag = index
            if index == 3 { button.setTitleColor(.systemRed, for: .normal) }
            button.addTarget(self, action: #selector(self.actionTapped(_:)), for: .touchUpInside)
            self.actionButtons.append(button)
            self.view.addSubview(button)
        }
        self.view.addSubview(self.cancelButton)
        self.view.addSubview(self.saveButton)
        self.view.addSubview(self.titleLabel)
        self.view.addSubview(self.cardView)
        self.view.addSubview(self.hintLabel)

        self.applyBackground()
        self.updateBalance()
        self.rebuildStickers()
        self.observer = NotificationCenter.default.addObserver(forName: PhantomStore.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshArt()
            self?.updateBalance()
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = self.view.safeAreaInsets.top
        let w = self.view.bounds.width
        self.cancelButton.frame = CGRect(x: 12.0, y: top + 8.0, width: 90.0, height: 36.0)
        self.saveButton.frame = CGRect(x: w - 102.0, y: top + 8.0, width: 90.0, height: 36.0)
        self.titleLabel.frame = CGRect(x: 110.0, y: top + 8.0, width: max(0.0, w - 220.0), height: 36.0)
        let cardW = w - 32.0
        let cardH = floor(cardW * 0.62)
        self.cardView.frame = CGRect(x: 16.0, y: top + 60.0, width: cardW, height: cardH)
        self.gradient.frame = self.cardView.bounds
        self.balanceLabel.frame = CGRect(x: 12.0, y: cardH - 46.0, width: cardW - 24.0, height: 32.0)
        self.hintLabel.frame = CGRect(x: 20.0, y: self.cardView.frame.maxY + 10.0, width: w - 40.0, height: 52.0)
        var y = self.hintLabel.frame.maxY + 8.0
        for button in self.actionButtons {
            button.frame = CGRect(x: 16.0, y: y, width: w - 32.0, height: 46.0)
            y += 54.0
        }
        for sticker in self.state.stickers { self.layoutSticker(sticker.id) }
    }

    // MARK: drawing
    private func applyBackground() {
        let index = max(0, min(self.state.background, phantomCardBackgrounds.count - 1))
        let item = phantomCardBackgrounds[index]
        self.gradient.colors = [item.top.cgColor, item.bottom.cgColor]
    }

    private func updateBalance() {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = " "
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        let text = formatter.string(from: NSNumber(value: PhantomStore.shared.visualTonBalance)) ?? "0"
        self.balanceLabel.text = text + " GRAM"
    }

    private func gift(for sticker: PhantomSticker) -> PhantomGift? {
        return PhantomStore.shared.visualGifts.first(where: { $0.id == sticker.gift })
    }

    private func rebuildStickers() {
        for view in self.stickerViews.values { view.removeFromSuperview() }
        self.stickerViews = [:]
        self.state.stickers.removeAll(where: { self.gift(for: $0) == nil })
        for sticker in self.state.stickers {
            let view = UIImageView()
            view.contentMode = .scaleAspectFit
            view.isUserInteractionEnabled = true
            view.layer.cornerRadius = 12.0
            view.layer.borderColor = UIColor.white.cgColor
            let pan = UIPanGestureRecognizer(target: self, action: #selector(self.handlePan(_:)))
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(self.handlePinch(_:)))
            let rotation = UIRotationGestureRecognizer(target: self, action: #selector(self.handleRotation(_:)))
            for recognizer in [pan, pinch, rotation] as [UIGestureRecognizer] {
                recognizer.delegate = self
                view.addGestureRecognizer(recognizer)
            }
            self.cardView.insertSubview(view, belowSubview: self.balanceLabel)
            self.stickerViews[sticker.id] = view
        }
        self.refreshArt()
        for sticker in self.state.stickers { self.layoutSticker(sticker.id) }
        self.updateSelection()
    }

    private func refreshArt() {
        for sticker in self.state.stickers {
            if let view = self.stickerViews[sticker.id], let gift = self.gift(for: sticker) {
                view.image = phantomGiftImage(gift, side: 144.0)
            }
        }
    }

    private func layoutSticker(_ id: String) {
        guard let view = self.stickerViews[id], let sticker = self.state.stickers.first(where: { $0.id == id }) else { return }
        let w = self.cardView.bounds.width
        let h = self.cardView.bounds.height
        view.transform = .identity
        view.bounds = CGRect(x: 0.0, y: 0.0, width: self.stickerSide, height: self.stickerSide)
        view.center = CGPoint(x: CGFloat(sticker.x) * w, y: CGFloat(sticker.y) * h)
        view.transform = CGAffineTransform(rotationAngle: CGFloat(sticker.rotation)).scaledBy(x: CGFloat(sticker.scale), y: CGFloat(sticker.scale))
    }

    private func updateSelection() {
        for (id, view) in self.stickerViews { view.layer.borderWidth = id == self.selectedId ? 2.0 : 0.0 }
    }

    private func stickerIndex(of recognizer: UIGestureRecognizer) -> Int? {
        guard let view = recognizer.view else { return nil }
        guard let id = self.stickerViews.first(where: { $0.value === view })?.key else { return nil }
        self.selectedId = id
        self.updateSelection()
        return self.state.stickers.firstIndex(where: { $0.id == id })
    }

    // MARK: gestures
    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        guard let index = self.stickerIndex(of: recognizer) else { return }
        let t = recognizer.translation(in: self.cardView)
        recognizer.setTranslation(.zero, in: self.cardView)
        let w = max(self.cardView.bounds.width, 1.0)
        let h = max(self.cardView.bounds.height, 1.0)
        self.state.stickers[index].x = min(1.0, max(0.0, self.state.stickers[index].x + Double(t.x / w)))
        self.state.stickers[index].y = min(1.0, max(0.0, self.state.stickers[index].y + Double(t.y / h)))
        self.layoutSticker(self.state.stickers[index].id)
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard let index = self.stickerIndex(of: recognizer) else { return }
        self.state.stickers[index].scale = min(4.0, max(0.3, self.state.stickers[index].scale * Double(recognizer.scale)))
        recognizer.scale = 1.0
        self.layoutSticker(self.state.stickers[index].id)
    }

    @objc private func handleRotation(_ recognizer: UIRotationGestureRecognizer) {
        guard let index = self.stickerIndex(of: recognizer) else { return }
        self.state.stickers[index].rotation += Double(recognizer.rotation)
        recognizer.rotation = 0.0
        self.layoutSticker(self.state.stickers[index].id)
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }

    @objc private func cardTapped() {
        self.selectedId = nil
        self.updateSelection()
    }

    // MARK: buttons
    @objc private func cancelTapped() { self.dismiss(animated: true) }

    @objc private func saveTapped() {
        PhantomStore.shared.visualCard = self.state
        self.dismiss(animated: true)
    }

    @objc private func actionTapped(_ sender: UIButton) {
        switch sender.tag {
        case 0: self.chooseBackground()
        case 1: self.chooseSticker()
        case 2: self.removeSticker()
        default:
            self.state = PhantomCardState()
            self.selectedId = nil
            self.applyBackground()
            self.rebuildStickers()
        }
    }

    private func chooseBackground() {
        let alert = UIAlertController(title: self.ru ? "Фон" : "Background", message: nil, preferredStyle: .alert)
        for (index, item) in phantomCardBackgrounds.enumerated() {
            let name = self.ru ? item.ru : item.en
            alert.addAction(UIAlertAction(title: index == self.state.background ? "✓ " + name : name, style: .default, handler: { [weak self] _ in
                self?.state.background = index
                self?.applyBackground()
            }))
        }
        alert.addAction(UIAlertAction(title: self.ru ? "Отмена" : "Cancel", style: .cancel))
        self.present(alert, animated: true)
    }

    private func chooseSticker() {
        let gifts = PhantomStore.shared.visualGifts
        if gifts.isEmpty {
            let alert = UIAlertController(title: nil, message: self.ru ? "Сначала добавьте подарок в «NFT и подарки»." : "Add a gift in “NFT & Gifts” first.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            self.present(alert, animated: true)
            return
        }
        if self.state.stickers.count >= 12 {
            let alert = UIAlertController(title: nil, message: self.ru ? "На карточке может быть до 12 наклеек." : "A card can hold up to 12 stickers.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            self.present(alert, animated: true)
            return
        }
        let alert = UIAlertController(title: self.ru ? "Добавить наклейку" : "Add Sticker", message: nil, preferredStyle: .alert)
        for gift in gifts.reversed().prefix(40) {
            alert.addAction(UIAlertAction(title: gift.title, style: .default, handler: { [weak self] _ in
                guard let self = self else { return }
                let offset = Double(self.state.stickers.count % 5) * 0.06
                let sticker = PhantomSticker(id: UUID().uuidString, gift: gift.id, x: 0.5 + offset, y: 0.42 + offset, scale: 1.0, rotation: 0.0)
                self.state.stickers.append(sticker)
                self.selectedId = sticker.id
                self.rebuildStickers()
            }))
        }
        alert.addAction(UIAlertAction(title: self.ru ? "Отмена" : "Cancel", style: .cancel))
        self.present(alert, animated: true)
    }

    private func removeSticker() {
        guard !self.state.stickers.isEmpty else { return }
        let id = self.selectedId ?? self.state.stickers[self.state.stickers.count - 1].id
        self.state.stickers.removeAll(where: { $0.id == id })
        self.selectedId = nil
        self.rebuildStickers()
    }
}


/// Static picture of the GRAM card (background, stickers, balance) for the profile block. Local and visual only.
public func phantomCardPreviewView(width: CGFloat) -> UIView {
    let state = PhantomStore.shared.visualCard
    let height = floor(width * 0.62)
    let card = UIView(frame: CGRect(x: 0.0, y: 0.0, width: width, height: height))
    card.layer.cornerRadius = 18.0
    card.clipsToBounds = true
    let gradient = CAGradientLayer()
    let index = max(0, min(state.background, phantomCardBackgrounds.count - 1))
    gradient.colors = [phantomCardBackgrounds[index].top.cgColor, phantomCardBackgrounds[index].bottom.cgColor]
    gradient.frame = card.bounds
    card.layer.addSublayer(gradient)
    let side: CGFloat = 72.0
    for sticker in state.stickers {
        guard let gift = PhantomStore.shared.visualGifts.first(where: { $0.id == sticker.gift }) else { continue }
        let view = UIImageView(image: phantomGiftImage(gift, side: 144.0))
        view.bounds = CGRect(x: 0.0, y: 0.0, width: side, height: side)
        view.center = CGPoint(x: CGFloat(sticker.x) * width, y: CGFloat(sticker.y) * height)
        view.transform = CGAffineTransform(rotationAngle: CGFloat(sticker.rotation)).scaledBy(x: CGFloat(sticker.scale), y: CGFloat(sticker.scale))
        card.addSubview(view)
    }
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = " "
    formatter.maximumFractionDigits = 2
    let label = UILabel(frame: CGRect(x: 12.0, y: height - 46.0, width: width - 24.0, height: 32.0))
    label.text = (formatter.string(from: NSNumber(value: PhantomStore.shared.visualTonBalance)) ?? "0") + " GRAM"
    label.font = UIFont.systemFont(ofSize: 22.0, weight: .bold)
    label.textColor = .white
    card.addSubview(label)
    return card
}
