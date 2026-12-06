import SwiftUI

/// Main popover content shown when clicking the status bar icon
struct PopoverView: View {
    @ObservedObject var battery = BatteryService.shared
    @ObservedObject var charging = ChargingManager.shared
    @ObservedObject var settings = AppSettings.shared

    private var displayPercentage: Int {
        battery.batteryState.effectivePercentage(useHardware: settings.useHardwareBatteryPercentage)
    }

    private var adapterVisible: Bool {
        Self.adapterVisible(isPluggedIn: battery.batteryState.isPluggedIn, mode: charging.mode)
    }

    /// Adapter details show when charger is connected — including during force discharge
    /// where isPluggedIn may be false (IOKit reports battery source) but charger is physically present.
    static func adapterVisible(isPluggedIn: Bool, mode: ChargingMode) -> Bool {
        isPluggedIn || mode == .discharging
    }

    private var canDischarge: Bool {
        Self.canDischarge(
            isPluggedIn: battery.batteryState.isPluggedIn,
            percentage: displayPercentage,
            chargeLimit: settings.chargeLimit,
            isHelperInstalled: charging.isHelperInstalled,
            chargingAPI: charging.chargingAPI
        )
    }

    /// Pure function for testability
    static func canDischarge(isPluggedIn: Bool, percentage: Int, chargeLimit: Int, isHelperInstalled: Bool, chargingAPI: SMCChargingAPI) -> Bool {
        isPluggedIn && percentage > chargeLimit && isHelperInstalled && chargingAPI != .unknown
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, AppStyle.Padding.horizontalSection)
                .padding(.top, AppStyle.Padding.verticalHeaderTop)
                .padding(.bottom, AppStyle.Padding.verticalHeaderBottom)

            Divider()

            batteryBar
                .padding(.horizontal, AppStyle.Padding.horizontalSection)
                .padding(.vertical, AppStyle.Padding.verticalBatteryBar)

            if settings.showPowerFlow {
                PowerFlowView(battery: battery.batteryState, mode: charging.mode)
                    .padding(.horizontal, AppStyle.Padding.horizontalSection)
                    .padding(.bottom, AppStyle.Padding.verticalHeaderBottom)
            }

            if !charging.isHelperInstalled {
                helperWarning
                    .padding(.horizontal, AppStyle.Padding.horizontalSection)
                    .padding(.vertical, AppStyle.Padding.verticalWarning)
            }

            if charging.systemChargeLimitConflict {
                systemLimitWarning
                    .padding(.horizontal, AppStyle.Padding.horizontalSection)
                    .padding(.vertical, AppStyle.Padding.verticalWarning)
            }

            Divider()

            detailsGrid
                .padding(.horizontal, AppStyle.Padding.horizontalSection)
                .padding(.vertical, AppStyle.Padding.verticalDetails)

            Divider()

            bottomBar
                .padding(.horizontal, AppStyle.Padding.horizontalSection)
                .padding(.vertical, AppStyle.Padding.verticalBottomBar)
        }
        .frame(width: AppStyle.Dimensions.popoverWidth)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: AppStyle.Spacing.tiny) {
                Text("Limit: \(settings.chargeLimit)%")
                    .font(AppStyle.Typography.headerTitle)
                    .foregroundStyle(.primary)

                HStack(spacing: AppStyle.Spacing.compact) {
                    Image(systemName: charging.systemChargeLimitConflict
                          ? "exclamationmark.triangle.fill"
                          : charging.mode.statusBarIcon)
                        .font(.system(size: AppStyle.IconSize.compact))
                    Text(charging.systemChargeLimitConflict
                         ? "System Limit Active"
                         : charging.mode.displayName)
                        .font(AppStyle.Typography.bodyCompact)
                }
                .foregroundStyle(charging.systemChargeLimitConflict ? .orange : .secondary)
            }

            Spacer()

            if charging.mode == .topUp {
                Button(action: { charging.cancelTopUp() }) {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: AppStyle.IconSize.headerAction))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.red)
                .help("Cancel Top Up")
            } else if charging.mode == .discharging {
                Button(action: { charging.stopDischarge() }) {
                    Image(systemName: "stop.circle")
                        .font(.system(size: AppStyle.IconSize.headerAction))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.red)
                .help("Stop Discharge")
            } else {
                Button(action: { charging.startTopUp() }) {
                    Image(systemName: "arrow.up.to.line.circle")
                        .font(.system(size: AppStyle.IconSize.headerAction))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!battery.batteryState.isPluggedIn || !charging.isHelperInstalled || charging.chargingAPI == .unknown)
                .help("Top Up to 100%")

                Button(action: { charging.startDischarge() }) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: AppStyle.IconSize.headerAction))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!canDischarge)
                .help("Discharge to Limit")
            }

            SettingsLink {
                Image(systemName: "gear")
                    .font(.system(size: AppStyle.IconSize.headerAction))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
    }

    // MARK: - Battery Bar

    private var batteryBar: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let percentage = CGFloat(displayPercentage) / 100.0
            let limitPosition = CGFloat(settings.chargeLimit) / 100.0
            let sailingLower = CGFloat(settings.sailingLowerBound) / 100.0

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: AppStyle.CornerRadius.medium)
                    .fill(Color(nsColor: .quaternarySystemFill))

                RoundedRectangle(cornerRadius: AppStyle.CornerRadius.medium)
                    .fill(batteryColor)
                    .frame(width: width * percentage)

                if settings.sailingModeEnabled {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.3))
                        .frame(width: AppStyle.Dimensions.sailingIndicatorWidth)
                        .offset(x: width * sailingLower)
                }

                Rectangle()
                    .fill(Color.primary.opacity(0.6))
                    .frame(width: AppStyle.Dimensions.limitIndicatorWidth)
                    .offset(x: width * limitPosition - 1)

                HStack {
                    modeIcon
                        .font(.system(size: AppStyle.IconSize.standard, weight: .bold))
                    Text("\(displayPercentage)%")
                        .font(AppStyle.Typography.batteryPercentage)
                }
                .foregroundStyle(percentage > 0.3 ? .white : .primary)
                .padding(.leading, AppStyle.Spacing.medium)
            }
        }
        .frame(height: AppStyle.Dimensions.batteryBarHeight)
    }

    @ViewBuilder
    private var modeIcon: some View {
        switch charging.mode {
        case .charging, .topUp:
            Image(systemName: "bolt.fill")
        case .discharging:
            Image(systemName: "bolt.fill")
                .rotationEffect(.degrees(180))
        case .sailing:
            Image(systemName: "wind")
        case .heatProtection:
            Image(systemName: "thermometer.sun.fill")
        default:
            EmptyView()
        }
    }

    private var batteryColor: Color {
        switch charging.mode {
        case .charging, .topUp:
            return .green
        case .discharging:
            return .orange
        case .heatProtection:
            return .red
        case .sailing:
            return .blue
        default:
            if displayPercentage <= 20 {
                return .red
            }
            return .green
        }
    }

    // MARK: - Details Grid

    private var detailsGrid: some View {
        let state = battery.batteryState
        let items = settings.popoverDetailItems

        return VStack(spacing: AppStyle.Spacing.standard) {
            ForEach(items) { item in
                if let row = detailValue(for: item, state: state) {
                    detailRow(row.label, value: row.value)
                }
            }

            if !battery.smcAvailable {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: AppStyle.IconSize.compact))
                    Text("SMC not available — detailed data unavailable")
                        .font(AppStyle.Typography.caption)
                }
                .foregroundStyle(.orange)
                .padding(.top, AppStyle.Spacing.compact)
            }
        }
    }

    private func detailValue(for item: PopoverDetailItem, state: BatteryState) -> (label: String, value: String)? {
        switch item {
        case .temperature:
            guard let temp = state.temperature else { return nil }
            return ("Temperature", TemperatureDisplay.format(temp))
        case .batteryHealth:
            guard let health = state.healthPercentage else { return nil }
            return ("Battery Health", String(format: "%.1f%%", health))
        case .cycleCount:
            guard let cycles = state.cycleCount else { return nil }
            return ("Cycle Count", "\(cycles)")
        case .timeRemaining:
            return charging.mode.timeRemainingDisplay(
                chargeLimit: settings.chargeLimit,
                percentage: displayPercentage,
                timeToFull: state.timeToFull,
                timeToEmpty: state.timeToEmpty
            )
        case .systemPower:
            guard let power = state.systemPower, power > 0 else { return nil }
            return ("System Power", String(format: "%.1f W", power))
        case .adapterPower:
            guard adapterVisible, let power = state.adapterPower, power > 0 else { return nil }
            if let max = state.adapterInfo?.watts, max > 0 {
                return ("Adapter Power", String(format: "%.1f W of %d W", power, max))
            }
            return ("Adapter Power", String(format: "%.1f W", power))
        case .adapterName:
            guard adapterVisible, let info = state.adapterInfo else { return nil }
            return ("Adapter", info.name)
        case .adapterManufacturer:
            guard adapterVisible, let mfr = state.adapterInfo?.manufacturer else { return nil }
            return ("Manufacturer", mfr)
        case .adapterModel:
            guard adapterVisible, let model = state.adapterInfo?.model else { return nil }
            return ("Model", model)
        case .adapterSerial:
            guard adapterVisible, let serial = state.adapterInfo?.serial else { return nil }
            return ("Serial", serial)
        case .adapterVoltage:
            guard adapterVisible, let info = state.adapterInfo else { return nil }
            return ("Adapter Voltage", String(format: "%.2f V", info.voltage))
        case .adapterCurrent:
            guard adapterVisible, let info = state.adapterInfo else { return nil }
            return ("Adapter Current", String(format: "%.3f A", info.current))
        case .voltage:
            guard let voltage = state.voltage else { return nil }
            return ("Battery Voltage", String(format: "%.2f V", voltage))
        case .amperage:
            guard let amperage = state.amperage else { return nil }
            return ("Battery Current", String(format: "%.3f A", amperage))
        case .currentCapacity:
            guard let current = state.currentCapacity, let max = state.maxCapacity else { return nil }
            return ("Capacity", "\(current) / \(max) mAh")
        case .designCapacity:
            guard let design = state.designCapacity else { return nil }
            return ("Design Capacity", "\(design) mAh")
        case .batteryPower:
            guard let power = state.batteryPower else { return nil }
            return ("Battery Power", String(format: "%.1f W", power))
        case .notChargingReason:
            guard let reason = state.notChargingReason, reason != 0 else { return nil }
            return ("Not Charging", String(format: "0x%016llX", reason))
        }
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(AppStyle.Typography.bodyCompact)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(AppStyle.Typography.detailValue)
                .foregroundStyle(battery.batteryState.isStale ? .secondary : .primary)
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        HStack {
            HStack(spacing: AppStyle.Spacing.standard) {
                Text("\(settings.chargeLimit)%")
                    .font(AppStyle.Typography.detailValue)
                    .frame(width: 35)

                Slider(
                    value: Binding(
                        get: { Double(settings.chargeLimit) },
                        set: { settings.chargeLimit = Int(($0 / 5).rounded() * 5) }
                    ),
                    in: 20...100
                )
                .controlSize(.small)
            }

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(AppStyle.Typography.bodyCompact)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Helper Warning

    private var needsHelperApproval: Bool {
        HelperInstaller.status == .requiresApproval
    }

    private var helperWarning: some View {
        WarningBannerView(
            message: needsHelperApproval
                ? "Helper needs approval in System Settings"
                : "Helper not installed — charging control unavailable"
        ) {
            if needsHelperApproval {
                Button("Approve") {
                    HelperInstaller.openSystemSettings()
                }
            } else {
                Button("Install") {
                    if HelperInstaller.register() {
                        charging.connectToHelper()
                    }
                }
            }
        }
    }

    // MARK: - System Limit Warning

    private var systemLimitWarning: some View {
        WarningBannerView(
            message: "macOS Charge Limit is preventing charging",
            lineLimit: 2
        ) {
            Button("Open") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
            }
        }
    }
}

/// Reusable warning banner layout component for popovers
struct WarningBannerView<Action: View>: View {
    let iconName: String
    let message: String
    let lineLimit: Int?
    let action: Action

    init(
        iconName: String = "exclamationmark.triangle.fill",
        message: String,
        lineLimit: Int? = nil,
        @ViewBuilder action: () -> Action
    ) {
        self.iconName = iconName
        self.message = message
        self.lineLimit = lineLimit
        self.action = action()
    }

    var body: some View {
        HStack(spacing: AppStyle.Spacing.standard) {
            Image(systemName: iconName)
                .font(.system(size: AppStyle.IconSize.compact))
            Text(message)
                .font(AppStyle.Typography.caption)
                .lineLimit(lineLimit)
            Spacer()
            action
                .font(AppStyle.Typography.caption)
                .buttonStyle(.bordered)
                .controlSize(.mini)
        }
        .foregroundStyle(.orange)
    }
}
