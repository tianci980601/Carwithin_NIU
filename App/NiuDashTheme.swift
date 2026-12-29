import UIKit

// MARK: - 自定义仪表主题（天赐版新增；不改蓝牙协议层）

/// 一套可保存的骑行仪表主题。日/夜分别保存强调色与背景遮罩。
struct NiuDashTheme: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// 背景：0 雪山 / 1 日落余晖 / 2 纯黑 / 3–5 自定义照片槽位 / 6 水豚噜噜预置图 / 7 光域橙（专用绘制）
    var background: Int
    var accentHexDay: String
    var accentHexNight: String
    /// 车速字号缩放 0.7–1.3
    var speedScale: Double
    /// 车速位置：0 左 / 1 中 / 2 右
    var speedPosition: Int
    var showBattery: Bool
    var showTrip: Bool
    var showClock: Bool
    var showWeather: Bool
    var overlayDayPercent: Int
    var overlayNightPercent: Int

    static let luluBackground = 6
    /// 光域橙：深色底+橙色大圆弧速度表，画布专用绘制（风格致敬，不使用任何商标素材）。
    static let guangyuBackground = 7

    func accentHex(night: Bool) -> String { night ? accentHexNight : accentHexDay }
    func overlayPercent(night: Bool) -> Int {
        NiuDashPhotoOverlay.clamped(night ? overlayNightPercent : overlayDayPercent)
    }
    var clampedSpeedScale: CGFloat { CGFloat(max(0.7, min(1.3, speedScale))) }
    /// 车速数字横向偏移（虚拟坐标，表盘内）
    var speedOffsetX: CGFloat {
        switch speedPosition { case 0: return -42; case 2: return 42; default: return 0 }
    }

    static let presets: [NiuDashTheme] = [
        NiuDashTheme(id: "preset-lulu", name: "水豚噜噜", background: luluBackground,
                     accentHexDay: "#f59e0b", accentHexNight: "#fb923c",
                     speedScale: 1.0, speedPosition: 0,
                     showBattery: true, showTrip: true, showClock: true, showWeather: true,
                     overlayDayPercent: 10, overlayNightPercent: 5),
        NiuDashTheme(id: "preset-snow", name: "雪山", background: 0,
                     accentHexDay: "#0459ae", accentHexNight: "#54d0ef",
                     speedScale: 1.0, speedPosition: 1,
                     showBattery: true, showTrip: true, showClock: true, showWeather: true,
                     overlayDayPercent: 20, overlayNightPercent: 20),
        NiuDashTheme(id: "preset-sunset", name: "日落余晖", background: 1,
                     accentHexDay: "#a53c14", accentHexNight: "#ffbb72",
                     speedScale: 1.0, speedPosition: 1,
                     showBattery: true, showTrip: true, showClock: true, showWeather: true,
                     overlayDayPercent: 20, overlayNightPercent: 20),
        NiuDashTheme(id: "preset-guangyu", name: "光域橙", background: guangyuBackground,
                     accentHexDay: "#ff6900", accentHexNight: "#ff6900",
                     speedScale: 1.15, speedPosition: 1,
                     showBattery: true, showTrip: true, showClock: true, showWeather: false,
                     overlayDayPercent: 0, overlayNightPercent: 0),
        NiuDashTheme(id: "preset-black", name: "纯黑极简", background: 2,
                     accentHexDay: "#65e6ff", accentHexNight: "#58c8e3",
                     speedScale: 1.15, speedPosition: 1,
                     showBattery: true, showTrip: false, showClock: true, showWeather: false,
                     overlayDayPercent: 0, overlayNightPercent: 0)
    ]
}

/// 主题存储：多套保存/切换，JSON 存 UserDefaults。
enum NiuDashThemeStore {
    private static let themesKey = "niu.dash.themes.v1"
    private static let activeKey = "niu.dash.theme.active.v1"
    private static let enabledKey = "niu.dash.theme.enabled.v1"
    static let changedNotification = Notification.Name("niu.dash.theme.changed")

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            NotificationCenter.default.post(name: changedNotification, object: nil)
        }
    }

    static func loadThemes() -> [NiuDashTheme] {
        guard let data = UserDefaults.standard.data(forKey: themesKey),
              var themes = try? JSONDecoder().decode([NiuDashTheme].self, from: data),
              !themes.isEmpty else { return NiuDashTheme.presets }
        // 新版本新增的预置主题补进已保存列表（按 id 去重）。
        for preset in NiuDashTheme.presets where !themes.contains(where: { $0.id == preset.id }) {
            themes.append(preset)
        }
        return themes
    }

    static func saveThemes(_ themes: [NiuDashTheme]) {
        if let data = try? JSONEncoder().encode(themes) {
            UserDefaults.standard.set(data, forKey: themesKey)
        }
        NotificationCenter.default.post(name: changedNotification, object: nil)
    }

    static var activeID: String {
        get { UserDefaults.standard.string(forKey: activeKey) ?? NiuDashTheme.presets[0].id }
        set {
            UserDefaults.standard.set(newValue, forKey: activeKey)
            NotificationCenter.default.post(name: changedNotification, object: nil)
        }
    }

    /// 当前生效主题；未启用自定义主题时返回 nil，渲染走原有逻辑。
    static func activeTheme() -> NiuDashTheme? {
        guard isEnabled else { return nil }
        let themes = loadThemes()
        return themes.first(where: { $0.id == activeID }) ?? themes.first
    }

    static func luluBackgroundImage() -> UIImage? {
        NiuDashLuluImage.image
    }
}

// MARK: - 主题编辑器

final class NiuDashThemeEditorViewController: UIViewController {
    var onApply: (() -> Void)?

    private var themes = NiuDashThemeStore.loadThemes()
    private var editingIndex = 0
    private var previewNight = true

    private let previewView = UIImageView()
    private let themeControl = UISegmentedControl()
    private let nameField = UITextField()
    private let backgroundControl = UISegmentedControl(items: ["噜噜", "光域橙", "雪山", "日落", "纯黑", "照片1", "照片2", "照片3"])
    private let accentControl = UISegmentedControl(items: ["橙", "青", "蓝", "绿", "粉", "黄"])
    private let accentHexes = ["#fb923c", "#54d0ef", "#3b82f6", "#34d399", "#f472b6", "#facc15"]
    private let speedSlider = UISlider()
    private let speedValueLabel = UILabel()
    private let positionControl = UISegmentedControl(items: ["左", "中", "右"])
    private let overlaySlider = UISlider()
    private let overlayValueLabel = UILabel()
    private let dayNightControl = UISegmentedControl(items: ["日间预览", "夜间预览"])
    private var switches: [String: UISwitch] = [:]

    private var theme: NiuDashTheme {
        get { themes[editingIndex] }
        set { themes[editingIndex] = newValue }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "自定义主题"
        view.backgroundColor = .systemGroupedBackground
        if let idx = themes.firstIndex(where: { $0.id == NiuDashThemeStore.activeID }) {
            editingIndex = idx
        }
        buildUI()
        reloadControls()
    }

    private func buildUI() {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24)
        ])

        previewView.contentMode = .scaleAspectFit
        previewView.backgroundColor = .black
        previewView.layer.cornerRadius = 12
        previewView.clipsToBounds = true
        previewView.heightAnchor.constraint(equalTo: previewView.widthAnchor,
                                            multiplier: 255.0 / 345.0).isActive = true
        stack.addArrangedSubview(previewView)

        dayNightControl.selectedSegmentIndex = 1
        dayNightControl.addAction(UIAction { [weak self] _ in
            self?.previewNight = self?.dayNightControl.selectedSegmentIndex == 1
            self?.reloadControls()
        }, for: .valueChanged)
        stack.addArrangedSubview(dayNightControl)

        stack.addArrangedSubview(label("选择主题"))
        themeControl.addAction(UIAction { [weak self] _ in
            guard let self, self.themeControl.selectedSegmentIndex >= 0 else { return }
            self.editingIndex = min(self.themeControl.selectedSegmentIndex, self.themes.count - 1)
            self.reloadControls()
        }, for: .valueChanged)
        stack.addArrangedSubview(themeControl)

        let manageRow = UIStackView(arrangedSubviews: [
            button("新建", #selector(newTheme)),
            button("复制", #selector(copyTheme)),
            button("删除", #selector(deleteTheme))
        ])
        manageRow.axis = .horizontal
        manageRow.spacing = 10
        manageRow.distribution = .fillEqually
        stack.addArrangedSubview(manageRow)

        nameField.borderStyle = .roundedRect
        nameField.placeholder = "主题名称"
        nameField.addAction(UIAction { [weak self] _ in
            guard let self, let text = self.nameField.text, !text.isEmpty else { return }
            self.theme.name = text
            self.refreshThemeControl()
        }, for: .editingChanged)
        stack.addArrangedSubview(nameField)

        stack.addArrangedSubview(label("背景"))
        backgroundControl.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let map = [NiuDashTheme.luluBackground, NiuDashTheme.guangyuBackground, 0, 1, 2, 3, 4, 5]
            self.theme.background = map[max(0, self.backgroundControl.selectedSegmentIndex)]
            self.updatePreview()
        }, for: .valueChanged)
        stack.addArrangedSubview(backgroundControl)

        stack.addArrangedSubview(label("主题色（当前日/夜分别保存）"))
        accentControl.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let hex = self.accentHexes[max(0, self.accentControl.selectedSegmentIndex)]
            if self.previewNight { self.theme.accentHexNight = hex } else { self.theme.accentHexDay = hex }
            self.updatePreview()
        }, for: .valueChanged)
        stack.addArrangedSubview(accentControl)

        stack.addArrangedSubview(rowLabel("车速字号", speedValueLabel))
        speedSlider.minimumValue = 0.7
        speedSlider.maximumValue = 1.3
        speedSlider.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.theme.speedScale = Double(self.speedSlider.value)
            self.updatePreview()
        }, for: .valueChanged)
        stack.addArrangedSubview(speedSlider)

        stack.addArrangedSubview(label("车速位置"))
        positionControl.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.theme.speedPosition = max(0, self.positionControl.selectedSegmentIndex)
            self.updatePreview()
        }, for: .valueChanged)
        stack.addArrangedSubview(positionControl)

        stack.addArrangedSubview(rowLabel("背景遮罩", overlayValueLabel))
        overlaySlider.minimumValue = 0
        overlaySlider.maximumValue = 100
        overlaySlider.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let value = Int(self.overlaySlider.value.rounded())
            if self.previewNight { self.theme.overlayNightPercent = value }
            else { self.theme.overlayDayPercent = value }
            self.updatePreview()
        }, for: .valueChanged)
        stack.addArrangedSubview(overlaySlider)

        for (key, title) in [("battery", "显示电量"), ("trip", "显示里程"),
                             ("clock", "显示时间"), ("weather", "显示天气")] {
            let toggle = UISwitch()
            toggle.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                switch key {
                case "battery": self.theme.showBattery = toggle.isOn
                case "trip": self.theme.showTrip = toggle.isOn
                case "clock": self.theme.showClock = toggle.isOn
                default: self.theme.showWeather = toggle.isOn
                }
                self.updatePreview()
            }, for: .valueChanged)
            switches[key] = toggle
            let row = UIStackView(arrangedSubviews: [label(title), UIView(), toggle])
            row.axis = .horizontal
            row.alignment = .center
            stack.addArrangedSubview(row)
        }

        let apply = UIButton(type: .system)
        var config = UIButton.Configuration.filled()
        config.title = "保存并应用到仪表"
        apply.configuration = config
        apply.addAction(UIAction { [weak self] _ in self?.applyTheme() }, for: .touchUpInside)
        stack.addArrangedSubview(apply)

        let disable = UIButton(type: .system)
        disable.setTitle("停用自定义主题（恢复原背景）", for: .normal)
        disable.addAction(UIAction { [weak self] _ in
            NiuDashThemeStore.isEnabled = false
            self?.onApply?()
            self?.dismiss(animated: true)
        }, for: .touchUpInside)
        stack.addArrangedSubview(disable)

        // 弹射测速入口（驻车开启，骑行中不要操作手机）
        stack.addArrangedSubview(label("弹射测速（GPS 车速>1 自动起表，精度约0.3秒，仅供娱乐）"))
        let launchRow = UIStackView(arrangedSubviews: [
            button(NiuLaunchModeStore.isActive ? "退出弹射模式" : "进入弹射模式", #selector(toggleLaunch)),
            button("停表", #selector(stopLaunch)),
            button("重置成绩", #selector(resetLaunch))
        ])
        launchRow.axis = .horizontal
        launchRow.spacing = 10
        launchRow.distribution = .fillEqually
        stack.addArrangedSubview(launchRow)

        // 主题包分享：JSON 导入/导出（剪贴板）
        stack.addArrangedSubview(label("主题包分享"))
        let shareRow = UIStackView(arrangedSubviews: [
            button("导出当前主题JSON", #selector(exportTheme)),
            button("从剪贴板导入", #selector(importTheme))
        ])
        shareRow.axis = .horizontal
        shareRow.spacing = 10
        shareRow.distribution = .fillEqually
        stack.addArrangedSubview(shareRow)
    }

    @objc private func toggleLaunch() {
        NiuLaunchModeStore.isActive.toggle()
        onApply?()
        dismiss(animated: true)
    }

    @objc private func stopLaunch() {
        NiuLaunchTimer.shared.stop()
        onApply?()
    }

    @objc private func resetLaunch() {
        NiuLaunchTimer.shared.reset()
        onApply?()
    }

    @objc private func exportTheme() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(theme),
              let text = String(data: data, encoding: .utf8) else { return }
        UIPasteboard.general.string = text
        presentAlert("已复制主题 JSON", "把剪贴板内容发给朋友，对方在主题编辑器里点「从剪贴板导入」即可。")
    }

    @objc private func importTheme() {
        guard let text = UIPasteboard.general.string,
              let data = text.data(using: .utf8),
              var imported = try? JSONDecoder().decode(NiuDashTheme.self, from: data) else {
            presentAlert("导入失败", "剪贴板里没有可识别的主题 JSON。")
            return
        }
        imported.id = UUID().uuidString
        themes.append(imported)
        editingIndex = themes.count - 1
        reloadControls()
        presentAlert("导入成功", "已加入主题列表，点「保存并应用到仪表」生效。")
    }

    private func presentAlert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }

    private func label(_ text: String) -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = .preferredFont(forTextStyle: .subheadline)
        l.textColor = .secondaryLabel
        return l
    }

    private func rowLabel(_ text: String, _ value: UILabel) -> UIStackView {
        value.font = .preferredFont(forTextStyle: .subheadline)
        value.textColor = .secondaryLabel
        let row = UIStackView(arrangedSubviews: [label(text), UIView(), value])
        row.axis = .horizontal
        return row
    }

    private func button(_ title: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    @objc private func newTheme() {
        var t = theme
        t.id = UUID().uuidString
        t.name = "我的主题\(themes.count + 1)"
        themes.append(t)
        editingIndex = themes.count - 1
        reloadControls()
    }

    @objc private func copyTheme() {
        var t = theme
        t.id = UUID().uuidString
        t.name = theme.name + " 副本"
        themes.append(t)
        editingIndex = themes.count - 1
        reloadControls()
    }

    @objc private func deleteTheme() {
        guard themes.count > 1 else { return }
        themes.remove(at: editingIndex)
        editingIndex = max(0, editingIndex - 1)
        reloadControls()
    }

    private func applyTheme() {
        NiuDashThemeStore.saveThemes(themes)
        NiuDashThemeStore.activeID = theme.id
        NiuDashThemeStore.isEnabled = true
        onApply?()
        dismiss(animated: true)
    }

    private func refreshThemeControl() {
        themeControl.removeAllSegments()
        for (i, t) in themes.enumerated() {
            themeControl.insertSegment(withTitle: t.name, at: i, animated: false)
        }
        themeControl.selectedSegmentIndex = editingIndex
    }

    private func reloadControls() {
        refreshThemeControl()
        nameField.text = theme.name
        let map = [NiuDashTheme.luluBackground, NiuDashTheme.guangyuBackground, 0, 1, 2, 3, 4, 5]
        backgroundControl.selectedSegmentIndex = map.firstIndex(of: theme.background) ?? 0
        let hex = theme.accentHex(night: previewNight)
        accentControl.selectedSegmentIndex = accentHexes.firstIndex(of: hex) ?? 0
        speedSlider.value = Float(theme.speedScale)
        positionControl.selectedSegmentIndex = theme.speedPosition
        overlaySlider.value = Float(theme.overlayPercent(night: previewNight))
        switches["battery"]?.isOn = theme.showBattery
        switches["trip"]?.isOn = theme.showTrip
        switches["clock"]?.isOn = theme.showClock
        switches["weather"]?.isOn = theme.showWeather
        updatePreview()
    }

    /// 345×255 比例实时预览（示意数值，真实投屏走骑行仪表渲染）。
    private func updatePreview() {
        speedValueLabel.text = String(format: "%.0f%%", theme.speedScale * 100)
        overlayValueLabel.text = "\(theme.overlayPercent(night: previewNight))%"
        let size = CGSize(width: 690, height: 510)
        let accent = niuDashColor(theme.accentHex(night: previewNight))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        previewView.image = UIGraphicsImageRenderer(size: size, format: format).image { r in
            let ctx = r.cgContext
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            if theme.background == NiuDashTheme.luluBackground,
               let image = NiuDashThemeStore.luluBackgroundImage() {
                image.draw(in: CGRect(origin: .zero, size: size))
            } else {
                let palette = NiuDashAppearance.palette(
                    night: previewNight,
                    scene: NiuDashAppearance.clampedScene(theme.background))
                niuDashColor(palette.first ?? "#000000").setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                if palette.count > 1 {
                    niuDashColor(palette[1]).withAlphaComponent(0.55).setFill()
                    ctx.fill(CGRect(x: 0, y: size.height * 0.55,
                                    width: size.width, height: size.height * 0.45))
                }
            }
            let overlay = NiuDashPhotoOverlay.alpha(for: theme.overlayPercent(night: previewNight))
            ctx.setFillColor(UIColor(white: previewNight ? 0 : 1, alpha: overlay).cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))

            let ink = previewNight ? UIColor.white : UIColor.black
            func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ fontSize: CGFloat,
                      _ weight: UIFont.Weight, _ color: UIColor, center: Bool = false) {
                let font = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: weight)
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let w = (s as NSString).size(withAttributes: attrs).width
                (s as NSString).draw(at: CGPoint(x: center ? x - w / 2 : x, y: y), withAttributes: attrs)
            }
            if theme.background == NiuDashTheme.guangyuBackground {
                // 光域橙预览：粗圆弧 + 刻度 + 大数字
                let center = CGPoint(x: size.width / 2, y: size.height * 0.60)
                let radius = size.height * 0.40
                func arc(_ from: CGFloat, _ to: CGFloat, _ color: UIColor, _ width: CGFloat) {
                    let path = UIBezierPath()
                    let steps = 48
                    for i in 0...steps {
                        let a = from + (to - from) * CGFloat(i) / CGFloat(steps)
                        let pt = CGPoint(x: center.x + sin(a) * radius, y: center.y - cos(a) * radius)
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                    color.setStroke()
                    path.lineWidth = width
                    path.lineCapStyle = .round
                    path.stroke()
                }
                let a0 = -120 * CGFloat.pi / 180, a1 = 120 * CGFloat.pi / 180
                arc(a0, a1, UIColor(white: 0.22, alpha: 1), 16)
                arc(a0, a0 + (a1 - a0) * 0.0, accent, 16)
                text("0", center.x, center.y - 110, 170 * theme.clampedSpeedScale, .black, .white, center: true)
                text("km/h", center.x, center.y + 55, 34, .semibold, accent, center: true)
                if theme.showClock { text("21:36", 28, 22, 32, .bold, .white) }
                if theme.showBattery { text("86%", size.width - 130, 22, 36, .heavy, accent) }
                if theme.showTrip { text("本次里程 36.8 km", 28, size.height - 52, 28, .semibold, .white) }
                text("续航 72 km", size.width - 210, size.height - 52, 28, .semibold, .white)
                return
            }
            let speedX = size.width * 0.27 + theme.speedOffsetX * 2
            text("0", speedX, size.height * 0.22, 190 * theme.clampedSpeedScale, .black, ink, center: true)
            text("km/h", speedX, size.height * 0.62, 34, .semibold, accent, center: true)
            if theme.showWeather { text("☀ 8°C", 28, 22, 30, .bold, ink) }
            if theme.showClock { text("21:36", size.width - 140, 22, 32, .bold, ink) }
            if theme.showBattery {
                text("86%", size.width * 0.58, size.height * 0.30, 64, .heavy, accent)
                accent.setFill()
                ctx.fill(CGRect(x: size.width * 0.58, y: size.height * 0.47,
                                width: size.width * 0.34 * 0.86, height: 12))
            }
            if theme.showTrip {
                text("本次里程 36.8 km", 28, size.height - 52, 28, .semibold, ink)
            }
        }
    }
}

// MARK: - 弹射测速（GPS 车速驱动，走现有蓝牙投屏渲染，不改协议层）

/// 弹射测速开关。开启后骑行仪表渲染切换为弹射界面，关闭恢复正常仪表。
enum NiuLaunchModeStore {
    private static let activeKey = "niu.dash.launch.active.v1"
    static var isActive: Bool {
        get { UserDefaults.standard.bool(forKey: activeKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: activeKey)
            if newValue { NiuLaunchTimer.shared.reset() }
            NotificationCenter.default.post(name: NiuDashThemeStore.changedNotification, object: nil)
        }
    }
}

/// 弹射计时状态机：驻车待命 → GPS 车速 >1 km/h 自动起表 → 分段锁定 → 手动停表/重置。
/// 蓝牙投屏约 3 fps，计时精度约 0.3 秒，仅供娱乐。
final class NiuLaunchTimer {
    static let shared = NiuLaunchTimer()
    enum State { case ready, running, stopped }
    static let targets: [Double] = [25, 50, 75, 100]

    private let lock = NSLock()
    private var state: State = .ready
    private var startDate: Date?
    private var frozenElapsed: TimeInterval = 0
    private var splits: [Double: TimeInterval] = [:]
    private var topSpeed: Double = 0

    private init() {}

    func reset() {
        lock.lock(); defer { lock.unlock() }
        state = .ready
        startDate = nil
        frozenElapsed = 0
        splits = [:]
        topSpeed = 0
    }

    func stop(now: Date = Date()) {
        lock.lock(); defer { lock.unlock() }
        guard state == .running, let startDate else { return }
        frozenElapsed = max(0, now.timeIntervalSince(startDate))
        state = .stopped
    }

    /// 每帧渲染时喂入 GPS 车速；返回当前界面快照。
    func update(speedKmh: Double?, now: Date = Date())
        -> (state: State, elapsed: TimeInterval, splits: [Double: TimeInterval], topSpeed: Double) {
        lock.lock(); defer { lock.unlock() }
        if let speed = speedKmh, speed.isFinite, speed >= 0 {
            switch state {
            case .ready where speed > 1:
                state = .running
                startDate = now
                splits = [:]
                topSpeed = speed
            case .running:
                topSpeed = max(topSpeed, speed)
                if let startDate {
                    let elapsed = max(0, now.timeIntervalSince(startDate))
                    for target in Self.targets where speed >= target && splits[target] == nil {
                        splits[target] = elapsed
                    }
                }
            default:
                break
            }
        }
        let elapsed: TimeInterval
        switch state {
        case .ready: elapsed = 0
        case .running: elapsed = startDate.map { max(0, now.timeIntervalSince($0)) } ?? 0
        case .stopped: elapsed = frozenElapsed
        }
        return (state, elapsed, splits, topSpeed)
    }
}
