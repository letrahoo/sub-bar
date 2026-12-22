import SwiftUI
import AppKit
import Combine

enum PopoverTab: String, CaseIterable {
    case all = "全部"
    case sub = "订阅配额"
    case bal = "API 余额"
    case prefs = "偏好设置"

    func includes(_ item: EntrySnapshot) -> Bool {
        switch self {
        case .all, .prefs: return true
        case .sub: return item.kind == "subscription"
        case .bal: return item.kind == "balance"
        }
    }
}

struct PopoverView: View {
    @ObservedObject var state: AppState
    @State private var activeTab: PopoverTab = .all
    @State private var editingEntryID: String? = nil
    @State private var nowTick = Date()

    private let ticker = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .bottom) {
            HCTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                if activeTab != .prefs { summaryStrip }
                tabBar

                if activeTab == .prefs {
                    preferencesPane
                } else {
                    entriesScrollList
                }

                footerBar
            }

            if let toast = state.toastMessage {
                Text(toast)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(HCTheme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(HCTheme.textPrimary))
                    .shadow(color: Color.black.opacity(0.25), radius: 8, y: 2)
                    .padding(.bottom, 44)
                    .transition(.opacity)
            }
        }
        .frame(width: 400, height: 640)
        .tint(HCTheme.accent)
        .preferredColorScheme(.dark)
        .onReceive(ticker) { d in nowTick = d }
        .sheet(isPresented: $state.isEditorPresented) {
            EntryEditorView(state: state, entryID: editingEntryID) {
                state.isEditorPresented = false
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(HCTheme.accent)
                        .frame(width: 24, height: 24)
                    MaterialIcon.chart.glyph(20)
                        .foregroundStyle(HCTheme.bg)
                }
                VStack(alignment: .leading, spacing: 0.5) {
                    Text("SubBar")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(HCTheme.textPrimary)
                    Text(statusSubtitle)
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundColor(HCTheme.textMuted)
                }
            }

            Spacer()

            Button {
                state.showRemaining.toggle()
            } label: {
                Text(state.showRemaining ? "看剩余" : "看已用")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(HCTheme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(HCTheme.card))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(HCTheme.hairline, lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .help("切换百分比按剩余展示或按已用展示")

            IconButton(icon: .refresh, title: state.isLoading ? "正在刷新" : "刷新全部", busy: state.isLoading) {
                Task { await state.triggerRefreshAll() }
            }

            Button {
                editingEntryID = nil
                state.isEditorPresented = true
            } label: {
                MaterialIcon.add.label("添加", size: 13.5)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(HCTheme.bg)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(HCTheme.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var statusSubtitle: String {
        if state.errorMessage != nil && state.snapshot == nil {
            return "服务未连接"
        }
        if state.errorMessage != nil { return "连接中断 · 暂用缓存" }
        if let gen = state.snapshot?.generatedAt {
            return "\(TimeFmt.relativeAgo(gen, now: nowTick))更新"
        }
        return "同步中…"
    }

    // MARK: - Summary Strip

    private var summaryStrip: some View {
        let sum = state.snapshot?.summary
        let balStr = formatTotals(sum?.availableBalances)
        let monthStr = formatTotals(sum?.monthlyFixedCosts)

        return HStack(spacing: 8) {
            summaryBox(title: "可用余额", value: sum == nil ? "—" : balStr.isEmpty ? "暂无" : balStr)
            summaryBox(
                title: "固定月订阅",
                value: sum == nil ? "—" : monthStr.isEmpty ? "未设置" : "\(monthStr)/月"
            )
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    private func summaryBox(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(HCTheme.textMuted)
            Text(value)
                .font(.system(size: 14.5, weight: .semibold).monospacedDigit())
                .foregroundColor(HCTheme.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(HCTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(HCTheme.hairline, lineWidth: 0.75))
    }

    private func formatTotals(_ arr: [CurrencyTotal]?) -> String {
        guard let arr, !arr.isEmpty else { return "" }
        return arr.map { String(format: "%@%.2f", $0.symbol, $0.amount) }.joined(separator: " · ")
    }

    // MARK: - Tab Bar

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(PopoverTab.allCases, id: \.rawValue) { tab in
                let selected = activeTab == tab
                Button {
                    activeTab = tab
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? HCTheme.textPrimary : HCTheme.textMuted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(selected ? HCTheme.cardElevated : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    // MARK: - Entries Scroll List

    private var initialErrorEntries: [EntrySnapshot] {
        (state.snapshot?.entries ?? []).filter { $0.isInitialError }
    }

    private var filteredEntries: [EntrySnapshot] {
        (state.snapshot?.entries ?? []).filter { !$0.isInitialError && activeTab.includes($0) }
    }

    private var entriesScrollList: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let err = state.errorMessage, state.snapshot == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("未连接到本地/内网 SubBar Server")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(HCTheme.crit)
                        Text(err)
                            .font(.system(size: 12))
                            .foregroundColor(HCTheme.textSecondary)
                        Button("重试连接") {
                            Task { await state.loadAll() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 13).fill(HCTheme.card))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(HCTheme.crit.opacity(0.55), lineWidth: 1))
                } else {
                    discoverBanner
                    let pending = initialErrorEntries.filter(activeTab.includes)
                    if !pending.isEmpty {
                        Button {
                            activeTab = .prefs
                        } label: {
                            HStack {
                                MaterialIcon.warning.label("\(pending.count) 个入口首次同步失败", size: 14)
                                Spacer()
                                Text("查看原因")
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(HCTheme.warn)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(HCTheme.card, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(HCTheme.warn.opacity(0.35), lineWidth: 0.75))
                        }
                        .buttonStyle(.plain)
                    }
                    if state.snapshot == nil {
                        ProgressView("正在获取订阅与余额…").padding()
                    } else if filteredEntries.isEmpty && pending.isEmpty {
                        emptyPane
                    } else {
                        ForEach(filteredEntries) { item in
                            EntryCardView(
                                item: item,
                                showRemaining: state.showRemaining,
                                now: nowTick,
                                onTogglePin: {
                                    Task { await state.quickPatch(id: item.id, payload: ["pinned": !item.pinned]) }
                                },
                                onRefresh: {
                                    Task { await state.triggerRefreshOne(id: item.id, name: item.name) }
                                },
                                onEdit: {
                                    editingEntryID = item.id
                                    state.isEditorPresented = true
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private var discoverBanner: some View {
        let existingProviders = Set((state.snapshot?.entries ?? []).map { $0.provider })
        let pending = state.discoverHints.filter { !existingProviders.contains($0.provider) }
        if !pending.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text("检测到本机已登录账号（可免浏览器一键同步）：")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(HCTheme.accent)
                ForEach(pending) { hint in
                    Button {
                        Task {
                            let activePinnedCount = (state.snapshot?.entries ?? []).filter { !$0.isInitialError && $0.pinned }.count
                            await state.importDiscovery(
                                hintID: hint.id,
                                suggestedName: hint.suggestedName,
                                pinned: activePinnedCount < 2
                            )
                        }
                    } label: {
                        HStack {
                            MaterialIcon.link.label("同步 \(hint.suggestedName)", size: 14)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(HCTheme.textPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6.5)
                        .background(RoundedRectangle(cornerRadius: 8).fill(HCTheme.cardElevated))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(HCTheme.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(HCTheme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        }
    }

    private var emptyPane: some View {
        VStack(spacing: 10) {
            Text(activeTab == .all ? "还没有订阅或余额" : "暂无\(activeTab.rawValue)")
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundColor(HCTheme.textPrimary)
            Text("添加账号或本地脚本后，即可在此查看用量与余额。")
                .font(.system(size: 12))
                .foregroundColor(HCTheme.textMuted)
                .multilineTextAlignment(.center)
            Button {
                editingEntryID = nil
                state.isEditorPresented = true
            } label: {
                MaterialIcon.add.label("添加入口", size: 14)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(HCTheme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7.5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(HCTheme.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(26)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 13).fill(HCTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(HCTheme.hairline, lineWidth: 0.75))
    }

    // MARK: - Preferences Pane

    private var preferencesPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !initialErrorEntries.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("首次同步失败 (\(initialErrorEntries.count))")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(HCTheme.textSecondary)
                        Text("检查账号设置或重试同步。成功取得数据后，入口会自动出现在列表中。")
                            .font(.system(size: 11))
                            .foregroundColor(HCTheme.textMuted)
                        ForEach(initialErrorEntries) { item in
                            HStack(spacing: 8) {
                                Text(item.badge)
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundColor(HCTheme.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(HCTheme.cardElevated))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(HCTheme.textPrimary)
                                        .lineLimit(1)
                                    if let err = item.error, !err.isEmpty {
                                        Text(err)
                                            .font(.system(size: 10.5))
                                            .foregroundColor(HCTheme.crit)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                IconButton(icon: .refresh, title: "重试同步 \(item.name)", quiet: true) {
                                    Task { await state.triggerRefreshOne(id: item.id, name: item.name) }
                                }
                                IconButton(icon: .edit, title: "编辑 \(item.name)", quiet: true) {
                                    editingEntryID = item.id
                                    state.isEditorPresented = true
                                }
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 8).fill(HCTheme.bg.opacity(0.6)))
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(HCTheme.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(HCTheme.hairline, lineWidth: 0.75))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("菜单栏显示方式")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(HCTheme.textSecondary)
                    Picker("", selection: $state.menuBarStyle) {
                        ForEach(MenuBarDisplayStyle.allCases) { style in
                            Text(style.label).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.radioGroup)
                    Text("点击卡片上的图钉可在菜单栏显示该账号。双行模式最多显示两个账号。")
                        .font(.system(size: 11))
                        .foregroundColor(HCTheme.textMuted)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(HCTheme.card))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HCTheme.hairline, lineWidth: 0.75))

                VStack(alignment: .leading, spacing: 8) {
                    Text("服务连接")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(HCTheme.textSecondary)
                    TextField("http://127.0.0.1:8328", text: $state.serverURL)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Text("客户端同步间隔 (秒):")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(HCTheme.textSecondary)
                        Stepper("\(state.pollSeconds)s", value: $state.pollSeconds, in: 10...300, step: 10)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                        Spacer()
                        Button("重新连接") {
                            Task { await state.loadAll() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(HCTheme.card))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HCTheme.hairline, lineWidth: 0.75))

                HStack {
                    Toggle(isOn: Binding(
                        get: { state.launchAtLoginEnabled },
                        set: { state.setLaunchAtLogin($0) }
                    )) {
                        Text("登录 macOS 时自动启动菜单栏")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(HCTheme.textPrimary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(HCTheme.card))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HCTheme.hairline, lineWidth: 0.75))
            }
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 14)
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Button {
                if let url = state.webDashboardURL() {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                MaterialIcon.open.label("打开控制面板", size: 13.5)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(HCTheme.textSecondary)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                MaterialIcon.logout.label("退出", size: 13.5)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(HCTheme.textMuted)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(HCTheme.bg)
        .overlay(Rectangle().frame(height: 0.5).foregroundColor(HCTheme.hairline), alignment: .top)
    }
}

// MARK: - Segmented Tick Meter (Precision Instrument Style)

private struct SegmentedTickBar: View {
    let fraction: Double
    let activeColor: Color
    var paceMarkerFraction: Double? = nil
    var tickCount: Int = 46

    var body: some View {
        Canvas { ctx, size in
            let count = max(12, tickCount)
            let clamped = max(0.0, min(1.0, fraction))
            let activeTicks: Int
            if clamped <= 0 {
                activeTicks = 0
            } else {
                activeTicks = max(1, Int((clamped * Double(count)).rounded()))
            }

            let paceIndex: Int? = paceMarkerFraction.map { raw in
                let p = max(0.0, min(1.0, raw))
                return min(count - 1, max(0, Int((p * Double(count - 1)).rounded())))
            }

            let tickWidth: CGFloat = 2.4
            let totalTickWidth = CGFloat(count) * tickWidth
            let gap = count > 1 ? max(1.0, (size.width - totalTickWidth) / CGFloat(count - 1)) : 0
            let baseHeight = size.height - 3
            let yOffset: CGFloat = 1.5

            for i in 0..<count {
                let x = CGFloat(i) * (tickWidth + gap)
                let isPace = (paceIndex == i)
                let h = isPace ? size.height : baseHeight
                let y = isPace ? 0 : yOffset
                let rect = CGRect(x: x, y: y, width: tickWidth, height: h)
                let path = Path(roundedRect: rect, cornerRadius: tickWidth / 2)
                let color: Color
                if isPace {
                    color = HCTheme.accent
                } else if i < activeTicks {
                    color = activeColor
                } else {
                    color = HCTheme.tickInactive
                }
                ctx.fill(path, with: .color(color))
            }
        }
        .frame(height: 13)
    }
}

// MARK: - Individual Refined Card

struct EntryCardView: View {
    let item: EntrySnapshot
    let showRemaining: Bool
    let now: Date
    let onTogglePin: () -> Void
    let onRefresh: () -> Void
    let onEdit: () -> Void

    private var subtitleText: String? {
        if let em = item.accountEmail, !em.isEmpty {
            return em
        }
        if let plan = item.planLabel, !plan.isEmpty {
            return plan
        }
        return nil
    }

    private var hasFooterContent: Bool {
        if item.status != "ok" { return true }
        if let r = item.statusReason, !r.isEmpty { return true }
        return false
    }

    private var brand: (icon: MaterialIcon, color: Color) {
        HCTheme.resolveBrand(provider: item.provider, iconOverride: item.icon, accentOverride: item.accentColor)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Distinct Brand Header
            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(brand.color.opacity(0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(brand.color.opacity(0.32), lineWidth: 0.75)
                        )
                    brand.icon.glyph(16)
                        .foregroundStyle(brand.color)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(HCTheme.textPrimary)
                            .lineLimit(1)
                        Text(item.badge)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(brand.color)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(RoundedRectangle(cornerRadius: 4.5).fill(brand.color.opacity(0.14)))
                    }
                    if let sub = subtitleText {
                        Text(sub)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundColor(HCTheme.textMuted)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 2) {
                    if let dash = item.dashboardUrl, let url = URL(string: dash) {
                        IconButton(icon: .open, title: "打开官网面板", quiet: true) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    IconButton(icon: .pin, title: item.pinned ? "取消菜单栏置顶" : "置顶到菜单栏", selected: item.pinned, quiet: true, action: onTogglePin)
                    IconButton(icon: .refresh, title: "刷新 \(item.name)", quiet: true, action: onRefresh)
                    IconButton(icon: .edit, title: "编辑 \(item.name)", quiet: true, action: onEdit)
                }
            }

            // Subscription / Quota Windows
            if let windows = item.windows, !windows.isEmpty {
                VStack(spacing: 11) {
                    ForEach(Array(windows.enumerated()), id: \.element.id) { idx, w in
                        if idx > 0 {
                            Rectangle()
                                .fill(HCTheme.hairline)
                                .frame(height: 0.5)
                        }
                        windowRow(w)
                    }
                }
            }

            // Prepaid / API Balance
            if let bal = item.balance {
                if let windows = item.windows, !windows.isEmpty {
                    Rectangle()
                        .fill(HCTheme.hairline)
                        .frame(height: 0.5)
                }
                balanceBlock(bal)
            } else if (item.windows?.isEmpty ?? true), let details = item.details, !details.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.primaryMetric)
                        .font(.system(size: 21, weight: .semibold).monospacedDigit())
                        .foregroundColor(item.status == "ok" ? HCTheme.textPrimary : HCTheme.statusColor(item.status))
                    detailLine(details)
                }
            }

            if let err = item.error, !err.isEmpty {
                Text(err)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(HCTheme.crit)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(HCTheme.crit.opacity(0.12)))
            }

            if hasFooterContent {
                HStack(spacing: 6) {
                    Circle()
                        .fill(HCTheme.statusColor(item.status))
                        .frame(width: 6, height: 6)
                    Text(item.statusReason?.isEmpty == false ? item.statusReason! : TimeFmt.relativeAgo(item.fetchedAt, now: now))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(item.status == "ok" ? HCTheme.textMuted : HCTheme.statusColor(item.status))
                    Spacer()
                }
            }
        }
        .padding(.leading, 15)
        .padding(.trailing, 13)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 13).fill(HCTheme.card))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(brand.color.opacity(0.75))
                .frame(width: 3)
                .padding(.vertical, 11)
                .padding(.leading, 4)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(borderColorForStatus(item.status), lineWidth: item.status == "ok" ? 0.75 : 1.0)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 4, y: 1)
        .opacity(item.enabled ? 1.0 : 0.6)
    }

    private func borderColorForStatus(_ status: String) -> Color {
        switch status {
        case "critical", "error": return HCTheme.crit.opacity(0.65)
        case "warning", "stale": return HCTheme.warn.opacity(0.55)
        default: return HCTheme.hairline
        }
    }

    private func splitRatioDisplay(_ raw: String?) -> (String, String)? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !s.isEmpty,
              !s.contains("%"),
              let slash = s.firstIndex(of: "/") else {
            return nil
        }
        let left = s[..<slash].trimmingCharacters(in: .whitespacesAndNewlines)
        let right = s[s.index(after: slash)...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !left.isEmpty, !right.isEmpty else { return nil }
        return (left, right)
    }

    private func formatPercent(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded > 0 && rounded < 10 {
            return String(format: "%.1f%%", rounded)
        }
        if rounded > 90 && rounded < 100 {
            return String(format: "%.1f%%", rounded)
        }
        return String(format: "%.0f%%", rounded)
    }

    @ViewBuilder
    private func balanceBlock(_ bal: BalanceInfo) -> some View {
        let hasLimit = (bal.limit ?? 0) > 0
        if hasLimit, let lim = bal.limit {
            let usedVal = bal.used ?? max(0, lim - bal.available)
            let usedPct = max(0, min(100, (usedVal / lim) * 100))
            let remPct = max(0, min(100, (bal.available / lim) * 100))
            let shownPct = showRemaining ? remPct : usedPct
            let heroVal = showRemaining ? bal.available : usedVal
            let barColor: Color = usedPct >= 90 ? HCTheme.crit : (usedPct >= 75 ? HCTheme.warn : HCTheme.ok)

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .center) {
                    Text(showRemaining ? "可用余额" : "已消耗余额")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(HCTheme.textSecondary)
                    Spacer()
                    if let firstMeta = bal.details?.last {
                        Text(firstMeta.value)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(HCTheme.textMuted)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(String(format: "%@%.2f", bal.symbol, heroVal))
                        .font(.system(size: 22, weight: .semibold).monospacedDigit())
                        .foregroundColor(HCTheme.textPrimary)
                    Text(String(format: "/ %@%.2f", bal.symbol, lim))
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundColor(HCTheme.textMuted)
                    Spacer()
                    Text((showRemaining ? "剩余 " : "已用 ") + formatPercent(shownPct))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundColor(HCTheme.textMuted)
                }

                SegmentedTickBar(
                    fraction: shownPct / 100.0,
                    activeColor: barColor
                )

                if let details = bal.details, !details.isEmpty {
                    detailLine(details)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%@%.2f", bal.symbol, bal.available))
                        .font(.system(size: 23, weight: .semibold).monospacedDigit())
                        .foregroundColor(HCTheme.textPrimary)
                    Text("可用余额")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(HCTheme.textMuted)
                    Spacer()
                }
                if let details = bal.details, !details.isEmpty {
                    detailLine(details)
                }
            }
        }
    }

    private func detailLine(_ details: [KVDetail]) -> some View {
        let summary = details.prefix(4).map { "\($0.label) \($0.value)" }.joined(separator: "  ·  ")
        return Text(summary)
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundColor(HCTheme.textMuted)
            .lineLimit(2)
    }

    private func windowRow(_ w: QuotaWindow) -> some View {
        let isCycle = w.key == "cycle"
        let shownPct = (showRemaining && !isCycle) ? w.remainingPercent : w.usedPercent
        let cd = TimeFmt.countdown(to: w.resetsAt, now: now)

        let barColor: Color = {
            if isCycle { return HCTheme.accent }
            if w.usedPercent >= 90 { return HCTheme.crit }
            if w.usedPercent >= 75 { return HCTheme.warn }
            return HCTheme.ok
        }()

        let paceMarker: Double? = {
            guard !isCycle, let pace = w.paceDeltaPercent else { return nil }
            let elapsed = max(0, min(100, w.usedPercent - pace))
            return (showRemaining ? (100 - elapsed) : elapsed) / 100.0
        }()

        return VStack(alignment: .leading, spacing: 7) {
            // Line 1: Window label + clock countdown
            HStack(alignment: .center, spacing: 6) {
                Text(w.label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(HCTheme.textSecondary)
                Spacer()
                if !cd.isEmpty {
                    HStack(spacing: 3.5) {
                        MaterialIcon.clock.glyph(12)
                            .foregroundStyle(HCTheme.textMuted)
                        Text(cd)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(HCTheme.textMuted)
                    }
                } else if let pace = w.paceDeltaPercent, pace > 8 {
                    Text(String(format: "超前 +%.0f%%", pace))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundColor(HCTheme.warn)
                }
            }

            // Line 2: Hero value + denominator (or big %) + right-aligned percent / pace
            if let (lead, tail) = splitRatioDisplay(w.usedDisplay), !isCycle {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(lead)
                        .font(.system(size: 22, weight: .semibold).monospacedDigit())
                        .foregroundColor(HCTheme.textPrimary)
                    Text("/ \(tail)")
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundColor(HCTheme.textMuted)
                    Spacer()
                    Text((showRemaining ? "剩余 " : "已用 ") + formatPercent(shownPct))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundColor(HCTheme.textMuted)
                }
            } else if isCycle {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(w.usedDisplay ?? formatPercent(w.usedPercent))
                        .font(.system(size: 18, weight: .semibold).monospacedDigit())
                        .foregroundColor(HCTheme.textPrimary)
                    Spacer()
                    Text("已过 " + formatPercent(w.usedPercent))
                        .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        .foregroundColor(HCTheme.textMuted)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(formatPercent(shownPct))
                        .font(.system(size: 22, weight: .semibold).monospacedDigit())
                        .foregroundColor(HCTheme.textPrimary)
                    Text(showRemaining ? "剩余" : "已用")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(HCTheme.textMuted)
                    Spacer()
                    if let pace = w.paceDeltaPercent {
                        Text(pace > 8 ? String(format: "超前 +%.0f%%", pace) : "节奏稳健")
                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                            .foregroundColor(pace > 8 ? HCTheme.warn : HCTheme.ok.opacity(0.85))
                    }
                }
            }

            // Line 3: Segmented Tick Meter
            SegmentedTickBar(
                fraction: shownPct / 100.0,
                activeColor: barColor,
                paceMarkerFraction: paceMarker
            )
        }
    }
}
