import Foundation
import UIKit
import TelegramCore

/// PHANTOM "Craft Gifts": pick 2-4 of your local NFTs, the chance grows with the number of gifts. On success one new gift with mixed
/// traits appears; on failure the chosen gifts are lost. Local only: nothing is sent anywhere.
public final class PhantomCraftController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private struct Row {
        let slug: String
        let title: String
        let subtitle: String
    }

    private let ru: Bool = Locale.preferredLanguages.first?.hasPrefix("ru") ?? false
    private let table = UITableView(frame: .zero, style: .plain)
    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let chanceLabel = UILabel()
    private let craftButton = UIButton(type: .system)
    private let infoLabel = UILabel()
    private var rows: [Row] = []
    private var selected: [String] = []
    private var observer: NSObjectProtocol?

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

        self.titleLabel.text = self.ru ? "Крафт подарков" : "Craft Gifts"
        self.titleLabel.textColor = .white
        self.titleLabel.font = .systemFont(ofSize: 17.0, weight: .semibold)
        self.titleLabel.textAlignment = .center
        self.view.addSubview(self.titleLabel)

        self.closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        self.closeButton.tintColor = .white
        self.closeButton.addTarget(self, action: #selector(self.closePressed), for: .touchUpInside)
        self.view.addSubview(self.closeButton)

        self.infoLabel.text = self.ru ? "Выберите от 2 до 4 подарков. Чем больше подарков, тем выше шанс. При неудаче выбранные подарки пропадают." : "Choose 2 to 4 gifts. More gifts, higher chance. If crafting fails, the chosen gifts are lost."
        self.infoLabel.textColor = UIColor.white.withAlphaComponent(0.6)
        self.infoLabel.font = .systemFont(ofSize: 13.0)
        self.infoLabel.numberOfLines = 0
        self.infoLabel.textAlignment = .center
        self.view.addSubview(self.infoLabel)

        self.chanceLabel.textColor = .white
        self.chanceLabel.font = .systemFont(ofSize: 22.0, weight: .bold)
        self.chanceLabel.textAlignment = .center
        self.view.addSubview(self.chanceLabel)

        self.table.dataSource = self
        self.table.delegate = self
        self.table.backgroundColor = .clear
        self.table.separatorStyle = .none
        self.view.addSubview(self.table)

        self.craftButton.setTitleColor(.white, for: .normal)
        self.craftButton.titleLabel?.font = .systemFont(ofSize: 17.0, weight: .semibold)
        self.craftButton.layer.cornerRadius = 14.0
        self.craftButton.addTarget(self, action: #selector(self.craftPressed), for: .touchUpInside)
        self.view.addSubview(self.craftButton)

        self.observer = NotificationCenter.default.addObserver(forName: PhantomStore.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reload()
        }
        self.reload()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = self.view.bounds.width
        let bottom = self.view.safeAreaInsets.bottom
        self.titleLabel.frame = CGRect(x: 60.0, y: 12.0, width: width - 120.0, height: 30.0)
        self.closeButton.frame = CGRect(x: width - 52.0, y: 10.0, width: 44.0, height: 34.0)
        let infoSize = self.infoLabel.sizeThatFits(CGSize(width: width - 40.0, height: 200.0))
        self.infoLabel.frame = CGRect(x: 20.0, y: 52.0, width: width - 40.0, height: infoSize.height)
        self.chanceLabel.frame = CGRect(x: 16.0, y: self.infoLabel.frame.maxY + 8.0, width: width - 32.0, height: 32.0)
        let buttonY = self.view.bounds.height - bottom - 64.0
        self.craftButton.frame = CGRect(x: 16.0, y: buttonY, width: width - 32.0, height: 50.0)
        let tableY = self.chanceLabel.frame.maxY + 8.0
        self.table.frame = CGRect(x: 0.0, y: tableY, width: width, height: max(0.0, buttonY - 8.0 - tableY))
    }

    // MARK: data

    private func reload() {
        var result: [Row] = []
        for entry in PhantomStore.shared.marketGifts {
            if let unique = try? JSONDecoder().decode(StarGift.UniqueGift.self, from: entry.data) {
                result.append(Row(slug: entry.slug, title: "\(unique.title) #\(unique.number)", subtitle: entry.slug))
            }
        }
        self.rows = result
        self.selected = self.selected.filter { slug in result.contains(where: { $0.slug == slug }) }
        self.table.reloadData()
        self.updateSummary()
    }

    private func updateSummary() {
        let chance = PhantomStore.craftChance(count: self.selected.count)
        self.chanceLabel.text = (self.ru ? "Шанс: " : "Chance: ") + "\(chance)%"
        let enabled = self.selected.count >= 2
        self.craftButton.isEnabled = enabled
        self.craftButton.backgroundColor = enabled ? PhantomLook.tonColors.1 : UIColor.white.withAlphaComponent(0.15)
        self.craftButton.setTitle(self.ru ? "Скрафтить (\(self.selected.count)/4)" : "Craft (\(self.selected.count)/4)", for: .normal)
    }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if self.rows.isEmpty {
            let label = UILabel(frame: CGRect(x: 16.0, y: 0.0, width: tableView.bounds.width - 32.0, height: 120.0))
            label.text = self.ru ? "Нет NFT. Добавьте подарки в PHANTOM → Подарки." : "No NFTs yet. Add gifts in PHANTOM → Gifts."
            label.textColor = UIColor.white.withAlphaComponent(0.5)
            label.font = .systemFont(ofSize: 14.0)
            label.textAlignment = .center
            label.numberOfLines = 0
            tableView.tableFooterView = label
        } else {
            tableView.tableFooterView = UIView()
        }
        return self.rows.count
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        let row = self.rows[indexPath.row]
        cell.backgroundColor = .clear
        cell.textLabel?.text = row.title
        cell.textLabel?.textColor = .white
        cell.detailTextLabel?.text = row.subtitle
        cell.detailTextLabel?.textColor = UIColor.white.withAlphaComponent(0.5)
        let isSelected = self.selected.contains(row.slug)
        cell.imageView?.image = UIImage(systemName: isSelected ? "checkmark.circle.fill" : "circle")?.withTintColor(isSelected ? PhantomLook.tonColors.0 : UIColor.white.withAlphaComponent(0.4), renderingMode: .alwaysOriginal)
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        let slug = self.rows[indexPath.row].slug
        if let index = self.selected.firstIndex(of: slug) {
            self.selected.remove(at: index)
        } else if self.selected.count < 4 {
            self.selected.append(slug)
        }
        tableView.reloadRows(at: [indexPath], with: .none)
        self.updateSummary()
    }

    // MARK: actions

    @objc private func closePressed() {
        self.dismiss(animated: true)
    }

    @objc private func craftPressed() {
        guard self.selected.count >= 2 else { return }
        let chance = PhantomStore.craftChance(count: self.selected.count)
        let alert = UIAlertController(
            title: self.ru ? "Скрафтить подарок?" : "Craft a gift?",
            message: self.ru ? "Шанс успеха \(chance)%. При неудаче эти подарки будут потеряны." : "Success chance is \(chance)%. If it fails, these gifts will be lost.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: self.ru ? "Отмена" : "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: self.ru ? "Скрафтить" : "Craft", style: .destructive, handler: { [weak self] _ in
            guard let self = self else { return }
            let slugs = self.selected
            self.selected = []
            let result = PhantomStore.shared.craftMarketGifts(slugs: slugs)
            let message: String
            switch result {
            case let .success(gift)?:
                message = self.ru ? "Получен новый подарок: \(gift.title) #\(gift.number)" : "You received a new gift: \(gift.title) #\(gift.number)"
            case .failed?:
                message = self.ru ? "Крафт не удался. Выбранные подарки потеряны." : "Crafting failed. The chosen gifts are lost."
            case nil:
                message = self.ru ? "Не удалось скрафтить." : "Could not craft."
            }
            let done = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            done.addAction(UIAlertAction(title: "OK", style: .default))
            self.present(done, animated: true)
        }))
        self.present(alert, animated: true)
    }
}
