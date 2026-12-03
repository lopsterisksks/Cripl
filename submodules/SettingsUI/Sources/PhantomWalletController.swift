import Foundation
import UIKit
import TelegramCore

/// PHANTOM "Money" screen: the GRAM card with the local balance, Add Funds / Send, and the Transactions / Collectibles tabs.
/// Everything here is local to this device: no Telegram or TON call is made, nothing is sent anywhere.
public final class PhantomWalletController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private enum Tab: Int {
        case transactions = 0
        case collectibles = 1
    }

    private struct CollectibleRow {
        let title: String
        let subtitle: String
    }

    private let ru: Bool = Locale.preferredLanguages.first?.hasPrefix("ru") ?? false
    private let table = UITableView(frame: .zero, style: .plain)
    private let header = UIView()
    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let cardView = UIView()
    private let gradient = CAGradientLayer()
    private let diamond = UIImageView()
    private let balanceLabel = UILabel()
    private let nameLabel = UILabel()
    private let qrBadge = UIView()
    private let qrIcon = UIImageView()
    private let addButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .system)
    private let segmented = UISegmentedControl(items: [])
    private let hintLabel = UILabel()
    private var curTab: Tab = .transactions
    private var observer: NSObjectProtocol?

    private var transactions: [PhantomTransaction] = []
    private var collectibles: [CollectibleRow] = []

    public init() {
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .pageSheet
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let observer = self.observer { NotificationCenter.default.removeObserver(observer) }
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        let palette = PhantomLook.currentPalette
        self.view.backgroundColor = palette.background

        self.table.dataSource = self
        self.table.delegate = self
        self.table.backgroundColor = .clear
        self.table.separatorStyle = .none
        self.table.allowsSelection = false
        self.view.addSubview(self.table)

        self.titleLabel.text = self.ru ? "Деньги" : "Money"
        self.titleLabel.textColor = .white
        self.titleLabel.font = .systemFont(ofSize: 17.0, weight: .semibold)
        self.titleLabel.textAlignment = .center
        self.header.addSubview(self.titleLabel)

        self.closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        self.closeButton.tintColor = .white
        self.closeButton.addTarget(self, action: #selector(self.closePressed), for: .touchUpInside)
        self.header.addSubview(self.closeButton)

        // The card: blue gradient, diamond, balance, name, a small QR badge.
        self.cardView.layer.cornerRadius = 22.0
        self.cardView.clipsToBounds = true
        let colors = PhantomLook.tonColors
        self.gradient.colors = [colors.0.cgColor, colors.1.cgColor]
        self.gradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.gradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.cardView.layer.insertSublayer(self.gradient, at: 0)
        self.diamond.image = UIImage(systemName: "diamond.fill")
        self.diamond.tintColor = .white
        self.diamond.contentMode = .scaleAspectFit
        self.cardView.addSubview(self.diamond)
        self.balanceLabel.textColor = .white
        self.balanceLabel.font = .systemFont(ofSize: 30.0, weight: .bold)
        self.balanceLabel.adjustsFontSizeToFitWidth = true
        self.balanceLabel.minimumScaleFactor = 0.5
        self.cardView.addSubview(self.balanceLabel)
        self.nameLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        self.nameLabel.font = .systemFont(ofSize: 13.0, weight: .semibold)
        self.cardView.addSubview(self.nameLabel)
        self.qrBadge.backgroundColor = UIColor.white.withAlphaComponent(0.85)
        self.qrBadge.layer.cornerRadius = 7.0
        self.cardView.addSubview(self.qrBadge)
        self.qrIcon.image = UIImage(systemName: "qrcode")
        self.qrIcon.tintColor = UIColor(red: 0.05, green: 0.42, blue: 0.92, alpha: 1.0)
        self.qrIcon.contentMode = .scaleAspectFit
        self.qrBadge.addSubview(self.qrIcon)
        self.header.addSubview(self.cardView)

        for (button, title, action) in [(self.addButton, self.ru ? "Пополнить" : "Add Funds", #selector(self.addPressed)), (self.sendButton, self.ru ? "Отправить" : "Send", #selector(self.sendPressed))] {
            button.setTitle(title, for: .normal)
            button.setTitleColor(.white, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 16.0, weight: .semibold)
            button.backgroundColor = colors.1
            button.layer.cornerRadius = 14.0
            button.addTarget(self, action: action, for: .touchUpInside)
            self.header.addSubview(button)
        }

        self.segmented.insertSegment(withTitle: self.ru ? "Операции" : "Transactions", at: 0, animated: false)
        self.segmented.insertSegment(withTitle: self.ru ? "Коллекция" : "Collectibles", at: 1, animated: false)
        self.segmented.selectedSegmentIndex = 0
        self.segmented.addTarget(self, action: #selector(self.tabChanged), for: .valueChanged)
        self.header.addSubview(self.segmented)

        self.hintLabel.textColor = UIColor.white.withAlphaComponent(0.5)
        self.hintLabel.font = .systemFont(ofSize: 13.0)
        self.hintLabel.textAlignment = .center
        self.hintLabel.numberOfLines = 0

        self.table.tableHeaderView = self.header

        self.observer = NotificationCenter.default.addObserver(forName: PhantomStore.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reload()
        }
        self.reload()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.table.frame = self.view.bounds
        let width = self.view.bounds.width
        let side: CGFloat = 16.0
        var y: CGFloat = 12.0

        self.titleLabel.frame = CGRect(x: 60.0, y: y, width: width - 120.0, height: 30.0)
        self.closeButton.frame = CGRect(x: width - 52.0, y: y - 2.0, width: 44.0, height: 34.0)
        y += 44.0

        let cardHeight = (width - side * 2.0) * 0.58
        self.cardView.frame = CGRect(x: side, y: y, width: width - side * 2.0, height: cardHeight)
        self.gradient.frame = self.cardView.bounds
        self.diamond.frame = CGRect(x: 20.0, y: 20.0, width: 26.0, height: 26.0)
        self.balanceLabel.frame = CGRect(x: 20.0, y: 54.0, width: self.cardView.bounds.width - 40.0, height: 38.0)
        self.nameLabel.frame = CGRect(x: 20.0, y: cardHeight - 38.0, width: self.cardView.bounds.width - 100.0, height: 18.0)
        self.qrBadge.frame = CGRect(x: self.cardView.bounds.width - 56.0, y: cardHeight - 56.0, width: 36.0, height: 36.0)
        self.qrIcon.frame = self.qrBadge.bounds.insetBy(dx: 6.0, dy: 6.0)
        y += cardHeight + 14.0

        let buttonWidth = (width - side * 2.0 - 10.0) / 2.0
        self.addButton.frame = CGRect(x: side, y: y, width: buttonWidth, height: 48.0)
        self.sendButton.frame = CGRect(x: side + buttonWidth + 10.0, y: y, width: buttonWidth, height: 48.0)
        y += 48.0 + 14.0

        self.segmented.frame = CGRect(x: side, y: y, width: width - side * 2.0, height: 32.0)
        y += 32.0 + 12.0

        let newFrame = CGRect(x: 0.0, y: 0.0, width: width, height: y)
        if self.header.frame != newFrame {
            self.header.frame = newFrame
            self.table.tableHeaderView = self.header
        }
    }

    // MARK: data

    private func reload() {
        let store = PhantomStore.shared
        self.balanceLabel.text = String(format: "%.2f GRAM", store.visualTonBalance)
        let name = store.string(.ownName)
        self.nameLabel.text = (name.isEmpty ? "PHANTOM" : name).uppercased()

        self.transactions = store.visualTransactions.filter { $0.tonDelta != nil }.sorted { $0.date > $1.date }

        var rows: [CollectibleRow] = []
        for entry in store.marketGifts.sorted(by: { ($0.pinned ? 1 : 0) > ($1.pinned ? 1 : 0) }) {
            if let unique = try? JSONDecoder().decode(StarGift.UniqueGift.self, from: entry.data) {
                rows.append(CollectibleRow(title: "\(unique.title) #\(unique.number)", subtitle: entry.pinned ? (self.ru ? "Закреплён" : "Pinned") : "NFT"))
            }
        }
        for gift in store.visualGifts {
            rows.append(CollectibleRow(title: gift.title, subtitle: gift.isPinned ? (self.ru ? "Закреплён" : "Pinned") : (self.ru ? "Подарок" : "Gift")))
        }
        self.collectibles = rows
        self.table.reloadData()
    }

    public func numberOfSections(in tableView: UITableView) -> Int { return 1 }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        let count = self.curTab == .transactions ? self.transactions.count : self.collectibles.count
        if count == 0 {
            self.hintLabel.text = self.curTab == .transactions ? (self.ru ? "Операций пока нет" : "No transactions yet") : (self.ru ? "Здесь появятся ваши NFT и подарки" : "Your NFTs and gifts will appear here")
            self.hintLabel.frame = CGRect(x: 16.0, y: 0.0, width: tableView.bounds.width - 32.0, height: 80.0)
            tableView.tableFooterView = self.hintLabel
        } else {
            tableView.tableFooterView = UIView()
        }
        return count
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.backgroundColor = .clear
        cell.textLabel?.textColor = .white
        cell.detailTextLabel?.textColor = UIColor.white.withAlphaComponent(0.55)
        if self.curTab == .transactions {
            let item = self.transactions[indexPath.row]
            let delta = item.tonDelta ?? 0.0
            cell.textLabel?.text = item.title
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            cell.detailTextLabel?.text = formatter.string(from: item.date)
            let label = UILabel()
            label.font = .systemFont(ofSize: 16.0, weight: .semibold)
            label.textColor = delta >= 0.0 ? UIColor.systemGreen : UIColor.white
            label.text = String(format: "%@%.2f GRAM", delta >= 0.0 ? "+" : "−", abs(delta))
            label.sizeToFit()
            cell.accessoryView = label
        } else {
            let item = self.collectibles[indexPath.row]
            cell.textLabel?.text = item.title
            cell.detailTextLabel?.text = item.subtitle
            cell.imageView?.image = UIImage(systemName: "gift.fill")?.withTintColor(PhantomLook.tonColors.0, renderingMode: .alwaysOriginal)
        }
        return cell
    }

    // MARK: actions

    @objc private func closePressed() {
        self.dismiss(animated: true)
    }

    @objc private func tabChanged() {
        self.curTab = Tab(rawValue: self.segmented.selectedSegmentIndex) ?? .transactions
        self.table.reloadData()
    }

    @objc private func addPressed() {
        self.askAmount(title: self.ru ? "Пополнить" : "Add Funds", message: self.ru ? "Сколько GRAM добавить? Только на этом устройстве." : "How much GRAM to add? This device only.") { amount in
            PhantomStore.shared.setVisualTon(PhantomStore.shared.visualTonBalance + amount, title: self.ru ? "Пополнение · GRAM" : "Top Up · GRAM")
        }
    }

    @objc private func sendPressed() {
        self.askAmount(title: self.ru ? "Отправить" : "Send", message: self.ru ? "Сколько GRAM отправить? Реальный перевод не выполняется." : "How much GRAM to send? No real transfer is made.") { amount in
            let balance = PhantomStore.shared.visualTonBalance
            guard amount <= balance else {
                let alert = UIAlertController(title: nil, message: self.ru ? "Недостаточно средств" : "Not enough funds", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                self.present(alert, animated: true)
                return
            }
            PhantomStore.shared.setVisualTon(balance - amount, title: self.ru ? "Отправка · GRAM" : "Send · GRAM")
        }
    }

    private func askAmount(title: String, message: String, apply: @escaping (Double) -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addTextField { field in
            field.keyboardType = .decimalPad
            field.placeholder = "0.00"
        }
        alert.addAction(UIAlertAction(title: self.ru ? "Отмена" : "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "OK", style: .default, handler: { _ in
            let raw = (alert.textFields?.first?.text ?? "").replacingOccurrences(of: ",", with: ".")
            if let amount = Double(raw), amount.isFinite, amount > 0.0 {
                apply(amount)
            }
        }))
        self.present(alert, animated: true)
    }
}
