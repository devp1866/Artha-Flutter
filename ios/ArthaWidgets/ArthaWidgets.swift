import WidgetKit
import SwiftUI

// =============================================================================
// Constants & Keys
// Must match lib/core/services/widget_service.dart
// =============================================================================
let kAppGroupPrimary = "group.com.artha.artha"
let kAppGroupSecondary = "group.com.artha.app"

struct WidgetKeys {
    static let monthTotalFormatted = "month_total_formatted"
    static let monthLabel = "month_label"
    static let budgetRemainingFormatted = "budget_remaining_formatted"
    static let monthTotal = "month_total"
    static let budgetRemaining = "budget_remaining"
    
    // Ledger keys
    static let ledgerNetFormatted = "ledger_net_formatted"
    static let ledgerStatus = "ledger_status"
    static let ledgerReceiveFormatted = "ledger_receive_formatted"
    static let ledgerPayFormatted = "ledger_pay_formatted"
    static let ledgerNet = "ledger_net"

    // Category Analytics keys
    static let catTopName = "cat_top_name"
    static let catTopAmount = "cat_top_amount"
    static let catTopPercent = "cat_top_percent"
    static let catTopColor = "cat_top_color"
    static let catItemsJson = "cat_items_json"
}

// =============================================================================
// Multi-Container & File Reader Helper
// Seamlessly reads from App Group JSON file, UserDefaults suite, and CFPreferences.
// =============================================================================
struct WidgetStorage {
    private static let appGroup = "group.com.artha.artha"

    static func loadAllData() -> [String: String] {
        var result: [String: String] = [:]

        // 1. Direct atomic JSON file read from App Group Container (bypasses CFPreferences caching)
        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            let fileURL = containerURL.appendingPathComponent("artha_widget_data.json")
            if let data = try? Data(contentsOf: fileURL),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
                for (k, v) in json {
                    result[k] = v
                }
            }
        }

        // Dynamic parent bundle container check
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        let parentBundle = bundleId.components(separatedBy: ".").dropLast().joined(separator: ".")
        let dynamicGroup = "group.\(parentBundle)"
        if dynamicGroup != appGroup,
           let dynamicContainerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: dynamicGroup) {
            let fileURL = dynamicContainerURL.appendingPathComponent("artha_widget_data.json")
            if let data = try? Data(contentsOf: fileURL),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
                for (k, v) in json where result[k] == nil {
                    result[k] = v
                }
            }
        }

        // 2. UserDefaults suite
        for group in [appGroup, dynamicGroup, "group.com.artha.app"] {
            if let defaults = UserDefaults(suiteName: group) {
                for (k, v) in defaults.dictionaryRepresentation() {
                    if let str = v as? String, result[k] == nil {
                        result[k] = str
                    }
                }
            }
        }

        // 3. Direct CFPreferences fallback
        for key in [
            WidgetKeys.monthTotalFormatted,
            WidgetKeys.monthLabel,
            WidgetKeys.budgetRemainingFormatted,
            WidgetKeys.monthTotal,
            WidgetKeys.budgetRemaining,
            WidgetKeys.ledgerNetFormatted,
            WidgetKeys.ledgerStatus,
            WidgetKeys.ledgerReceiveFormatted,
            WidgetKeys.ledgerPayFormatted,
            WidgetKeys.ledgerNet,
            WidgetKeys.catTopName,
            WidgetKeys.catTopAmount,
            WidgetKeys.catTopPercent,
            WidgetKeys.catTopColor,
            WidgetKeys.catItemsJson
        ] {
            if result[key] == nil {
                let groupCF = appGroup as CFString
                if let cfVal = CFPreferencesCopyAppValue(key as CFString, groupCF) as? String {
                    result[key] = cfVal
                }
            }
        }

        return result
    }

    static func readString(key: String, fallback: String = "") -> String {
        let dict = loadAllData()
        if let val = dict[key], !val.isEmpty {
            return val
        }
        return fallback
    }

    static func readDouble(key: String, fallback: Double = 0.0) -> Double {
        let str = readString(key: key)
        if !str.isEmpty, let d = Double(str) {
            return d
        }
        return fallback
    }

    static func readOptionalDouble(key: String) -> Double? {
        let str = readString(key: key)
        if !str.isEmpty, let d = Double(str) {
            return d
        }
        return nil
    }
}

// =============================================================================
// Models
// =============================================================================
struct CategoryItem: Identifiable, Codable {
    var id: String { name }
    let name: String
    let amount: String
    let percent: Double
    let color: String
}

struct ArthaEntry: TimelineEntry {
    let date: Date
    let monthTotalFormatted: String
    let monthLabel: String
    let budgetRemainingFormatted: String
    let monthTotal: Double
    let budgetRemaining: Double?
    
    // Ledger fields
    let ledgerNetFormatted: String
    let ledgerStatus: String
    let ledgerReceiveFormatted: String
    let ledgerPayFormatted: String
    let ledgerNet: Double

    // Category Analytics
    let catTopName: String
    let catTopAmount: String
    let catTopPercent: String
    let catTopColor: String
    let categories: [CategoryItem]
}

// =============================================================================
// Timeline Provider
// =============================================================================
struct ArthaTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> ArthaEntry {
        ArthaEntry(
            date: Date(),
            monthTotalFormatted: "₹24,500",
            monthLabel: "October",
            budgetRemainingFormatted: "₹15,500 left",
            monthTotal: 24500,
            budgetRemaining: 15500,
            ledgerNetFormatted: "+₹4,200",
            ledgerStatus: "People owe you",
            ledgerReceiveFormatted: "₹6,000",
            ledgerPayFormatted: "₹1,800",
            ledgerNet: 4200,
            catTopName: "Food & Dining",
            catTopAmount: "₹9,800",
            catTopPercent: "40%",
            catTopColor: "F59E0B",
            categories: [
                CategoryItem(name: "Food & Dining", amount: "₹9,800", percent: 0.40, color: "F59E0B"),
                CategoryItem(name: "Shopping", amount: "₹6,100", percent: 0.25, color: "8B5CF6"),
                CategoryItem(name: "Transport", amount: "₹3,700", percent: 0.15, color: "3B82F6")
            ]
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ArthaEntry) -> ()) {
        completion(fetchCurrentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ArthaEntry>) -> ()) {
        let entry = fetchCurrentEntry()
        // Prevent WidgetKit budget throttling by scheduling next periodic refresh in 45 minutes.
        // User interactions in the app trigger immediate refreshes via WidgetCenter.shared.reloadAllTimelines().
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 45, to: Date()) ?? Date().addingTimeInterval(2700)
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }

    private func fetchCurrentEntry() -> ArthaEntry {
        let monthTotalFormatted = WidgetStorage.readString(key: WidgetKeys.monthTotalFormatted, fallback: "₹0")
        let monthLabel = WidgetStorage.readString(key: WidgetKeys.monthLabel, fallback: "Current Month")
        let budgetRemainingFormatted = WidgetStorage.readString(key: WidgetKeys.budgetRemainingFormatted, fallback: "No Budget")
        let monthTotal = WidgetStorage.readDouble(key: WidgetKeys.monthTotal, fallback: 0.0)
        let budgetRemaining = WidgetStorage.readOptionalDouble(key: WidgetKeys.budgetRemaining)
        
        let ledgerNetFormatted = WidgetStorage.readString(key: WidgetKeys.ledgerNetFormatted, fallback: "₹0")
        let ledgerStatus = WidgetStorage.readString(key: WidgetKeys.ledgerStatus, fallback: "All settled up")
        let ledgerReceiveFormatted = WidgetStorage.readString(key: WidgetKeys.ledgerReceiveFormatted, fallback: "₹0")
        let ledgerPayFormatted = WidgetStorage.readString(key: WidgetKeys.ledgerPayFormatted, fallback: "₹0")
        let ledgerNet = WidgetStorage.readDouble(key: WidgetKeys.ledgerNet, fallback: 0.0)

        let catTopName = WidgetStorage.readString(key: WidgetKeys.catTopName, fallback: "General")
        let catTopAmount = WidgetStorage.readString(key: WidgetKeys.catTopAmount, fallback: "₹0")
        let catTopPercent = WidgetStorage.readString(key: WidgetKeys.catTopPercent, fallback: "0%")
        let catTopColor = WidgetStorage.readString(key: WidgetKeys.catTopColor, fallback: "8B5CF6")
        
        var categories: [CategoryItem] = []
        let jsonStr = WidgetStorage.readString(key: WidgetKeys.catItemsJson)
        if !jsonStr.isEmpty, let data = jsonStr.data(using: .utf8) {
            categories = (try? JSONDecoder().decode([CategoryItem].self, from: data)) ?? []
        }
        
        return ArthaEntry(
            date: Date(),
            monthTotalFormatted: monthTotalFormatted,
            monthLabel: monthLabel,
            budgetRemainingFormatted: budgetRemainingFormatted,
            monthTotal: monthTotal,
            budgetRemaining: budgetRemaining,
            ledgerNetFormatted: ledgerNetFormatted,
            ledgerStatus: ledgerStatus,
            ledgerReceiveFormatted: ledgerReceiveFormatted,
            ledgerPayFormatted: ledgerPayFormatted,
            ledgerNet: ledgerNet,
            catTopName: catTopName,
            catTopAmount: catTopAmount,
            catTopPercent: catTopPercent,
            catTopColor: catTopColor,
            categories: categories
        )
    }
}

// =============================================================================
// Helper Extensions (Color, Container Background)
// =============================================================================
extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch clean.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 139, 92, 246)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

extension View {
    @ViewBuilder
    func applyWidgetBackground() -> some View {
        let background = LinearGradient(
            colors: [Color(hex: "0E0D16"), Color(hex: "171526")],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        if #available(iOSApplicationExtension 17.0, *) {
            self.containerBackground(for: .widget) {
                background
            }
        } else {
            self.background(background)
        }
    }
}

// =============================================================================
// 1. ArthaSpendWidget (Monthly Spend Tracker)
// =============================================================================
struct ArthaSpendWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: ArthaEntry

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumView
            } else {
                smallView
            }
        }
        .applyWidgetBackground()
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("ARTHA")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(Color(hex: "8B5CF6"))
                Spacer()
                Text(entry.monthLabel.prefix(3).uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(4)
                    .foregroundColor(.white.opacity(0.8))
            }

            Spacer()

            Text(entry.monthTotalFormatted)
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            Text("Monthly Spend")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white.opacity(0.6))

            Spacer()

            HStack(spacing: 4) {
                Circle()
                    .fill(Color(hex: "10B981"))
                    .frame(width: 6, height: 6)
                Text(entry.budgetRemainingFormatted)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .widgetURL(URL(string: "artha://insights"))
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("ARTHA")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundColor(Color(hex: "8B5CF6"))
                    Text("•")
                        .foregroundColor(.white.opacity(0.4))
                    Text(entry.monthLabel.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                }

                Spacer()

                Text(entry.monthTotalFormatted)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)

                Text("Total Spend this month")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }

            Divider()
                .background(Color.white.opacity(0.15))

            VStack(alignment: .leading, spacing: 10) {
                Text("BUDGET STATUS")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))

                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(hex: "10B981"))
                        .frame(width: 8, height: 8)
                    Text(entry.budgetRemainingFormatted)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                Text("Tap to view dynamic insights and category trends.")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .widgetURL(URL(string: "artha://insights"))
    }
}

struct ArthaSpendWidget: Widget {
    let kind: String = "ArthaSpendWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ArthaTimelineProvider()) { entry in
            ArthaSpendWidgetView(entry: entry)
        }
        .configurationDisplayName("Monthly Spend")
        .description("Track your monthly spending and budget progress at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// =============================================================================
// 2. ArthaQuickAddWidget (1-Tap Fast Shortcuts - Cleaned & Streamlined)
// =============================================================================
struct ArthaQuickAddWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: ArthaEntry

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumView
            } else {
                smallView
            }
        }
        .applyWidgetBackground()
    }

    private var smallView: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                quickActionSquare(title: "Expense", icon: "plus.circle.fill", color: "8B5CF6", url: "artha://add-expense")
                quickActionSquare(title: "Split", icon: "person.2.fill", color: "10B981", url: "artha://add-entry")
            }
            HStack(spacing: 8) {
                quickActionSquare(title: "Ledger", icon: "book.closed.fill", color: "3B82F6", url: "artha://ledger")
                quickActionSquare(title: "Insights", icon: "chart.pie.fill", color: "F59E0B", url: "artha://insights")
            }
        }
        .padding(12)
    }

    private func quickActionSquare(title: String, icon: String, color: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: color))
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.9))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.08))
            .cornerRadius(10)
        }
    }

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("QUICK SHORTCUTS")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(Color(hex: "8B5CF6"))
                Spacer()
                Text("Spent: \(entry.monthTotalFormatted)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
            }

            HStack(spacing: 10) {
                actionPill(title: "Add Expense", icon: "plus", color: "8B5CF6", url: "artha://add-expense")
                actionPill(title: "Split Bill", icon: "person.2.fill", color: "10B981", url: "artha://add-entry")
                actionPill(title: "Analytics", icon: "chart.pie.fill", color: "3B82F6", url: "artha://insights")
            }
        }
        .padding(16)
    }

    private func actionPill(title: String, icon: String, color: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color(hex: color).opacity(0.2))
                        .frame(width: 38, height: 38)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(hex: color))
                }
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.06))
            .cornerRadius(12)
        }
    }
}

struct ArthaQuickAddWidget: Widget {
    let kind: String = "ArthaQuickAddWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ArthaTimelineProvider()) { entry in
            ArthaQuickAddWidgetView(entry: entry)
        }
        .configurationDisplayName("Quick Actions")
        .description("Instant shortcuts to add expenses, split bills, and view analytics.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// =============================================================================
// 3. ArthaBudgetWidget (Budget Pulse Circular Gauge)
// =============================================================================
struct ArthaBudgetWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: ArthaEntry

    private var percentageSpent: Double {
        let total = entry.monthTotal + (entry.budgetRemaining ?? 0.0)
        guard total > 0 else { return 0.0 }
        return min(entry.monthTotal / total, 1.0)
    }

    private var statusColor: Color {
        if percentageSpent > 0.90 {
            return Color(hex: "F43F5E") // Crimson
        } else if percentageSpent > 0.75 {
            return Color(hex: "F59E0B") // Amber
        } else {
            return Color(hex: "10B981") // Mint Emerald
        }
    }

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumView
            } else {
                smallView
            }
        }
        .applyWidgetBackground()
    }

    private var smallView: some View {
        VStack(spacing: 8) {
            HStack {
                Text("BUDGET PULSE")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundColor(statusColor)
                Spacer()
            }

            Spacer()

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: CGFloat(percentageSpent))
                    .stroke(
                        statusColor,
                        style: StrokeStyle(lineWidth: 9, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 0) {
                    Text("\(Int(percentageSpent * 100))%")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text("used")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .frame(width: 68, height: 68)

            Spacer()

            Text(entry.budgetRemainingFormatted)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)
        }
        .padding(12)
        .widgetURL(URL(string: "artha://home"))
    }

    private var mediumView: some View {
        HStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: CGFloat(percentageSpent))
                    .stroke(
                        statusColor,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 1) {
                    Text("\(Int(percentageSpent * 100))%")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text("spent")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .frame(width: 82, height: 82)

            VStack(alignment: .leading, spacing: 6) {
                Text("BUDGET HEALTH")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(statusColor)

                Text(entry.budgetRemainingFormatted)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)

                Text("Spent: \(entry.monthTotalFormatted)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))

                HStack(spacing: 4) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)
                    Text(percentageSpent > 0.9 ? "Approaching Limit" : (percentageSpent > 0.75 ? "Moderate Spending" : "Optimal Pace"))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(statusColor)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .widgetURL(URL(string: "artha://home"))
    }
}

struct ArthaBudgetWidget: Widget {
    let kind: String = "ArthaBudgetWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ArthaTimelineProvider()) { entry in
            ArthaBudgetWidgetView(entry: entry)
        }
        .configurationDisplayName("Budget Pulse")
        .description("Track your budget gauge, percentage spent, and remaining balance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// =============================================================================
// 4. ArthaLedgerWidget (Personal Debt & Split Ledger)
// =============================================================================
struct ArthaLedgerWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: ArthaEntry

    private var netColor: Color {
        if entry.ledgerNet > 0 {
            return Color(hex: "10B981") // Mint Emerald (receive)
        } else if entry.ledgerNet < 0 {
            return Color(hex: "F43F5E") // Crimson (pay)
        } else {
            return Color.white
        }
    }

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumView
            } else {
                smallView
            }
        }
        .applyWidgetBackground()
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("LEDGER")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(Color(hex: "3B82F6"))
                Spacer()
                Image(systemName: "person.2.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
            }

            Spacer()

            Text(entry.ledgerNetFormatted)
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .foregroundColor(netColor)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            Text(entry.ledgerStatus)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .lineLimit(1)

            Spacer()

            HStack(spacing: 8) {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.down.left")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Color(hex: "10B981"))
                    Text(entry.ledgerReceiveFormatted)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.8))
                }
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Color(hex: "F43F5E"))
                    Text(entry.ledgerPayFormatted)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.8))
                }
            }
        }
        .padding(14)
        .widgetURL(URL(string: "artha://ledger"))
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("PERSONAL LEDGER")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundColor(Color(hex: "3B82F6"))
                }

                Spacer()

                Text(entry.ledgerNetFormatted)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(netColor)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)

                Text(entry.ledgerStatus)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
            }

            Divider()
                .background(Color.white.opacity(0.15))

            VStack(spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("YOU'LL RECEIVE")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(Color(hex: "10B981"))
                        Text(entry.ledgerReceiveFormatted)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Image(systemName: "arrow.down.left.circle.fill")
                        .foregroundColor(Color(hex: "10B981"))
                }
                .padding(8)
                .background(Color.white.opacity(0.06))
                .cornerRadius(8)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("YOU OWE")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(Color(hex: "F43F5E"))
                        Text(entry.ledgerPayFormatted)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right.circle.fill")
                        .foregroundColor(Color(hex: "F43F5E"))
                }
                .padding(8)
                .background(Color.white.opacity(0.06))
                .cornerRadius(8)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(16)
        .widgetURL(URL(string: "artha://ledger"))
    }
}

struct ArthaLedgerWidget: Widget {
    let kind: String = "ArthaLedgerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ArthaTimelineProvider()) { entry in
            ArthaLedgerWidgetView(entry: entry)
        }
        .configurationDisplayName("Personal Ledger")
        .description("Keep track of your split debts, who owes you, and what you owe.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// =============================================================================
// 5. ArthaCategoryWidget (Spending by Category Analytics)
// =============================================================================
struct ArthaCategoryWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: ArthaEntry

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumView
            } else {
                smallView
            }
        }
        .applyWidgetBackground()
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("TOP CATEGORY")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundColor(Color(hex: entry.catTopColor))
                Spacer()
                Text(entry.catTopPercent)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(hex: entry.catTopColor).opacity(0.2))
                    .cornerRadius(4)
                    .foregroundColor(Color(hex: entry.catTopColor))
            }

            Spacer()

            Text(entry.catTopAmount)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            Text(entry.catTopName)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)

            Spacer()

            // Proportional progress bar
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 6)
                Capsule()
                    .fill(Color(hex: entry.catTopColor))
                    .frame(width: max(20, min(120, CGFloat(Double(entry.catTopPercent.replacingOccurrences(of: "%", with: "")) ?? 30) * 1.2)), height: 6)
            }
        }
        .padding(14)
        .widgetURL(URL(string: "artha://insights"))
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("CATEGORIES")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(Color(hex: "8B5CF6"))

                Spacer()

                Text(entry.catTopName)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(entry.catTopAmount)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(hex: entry.catTopColor))
                    .lineLimit(1)

                Text("\(entry.catTopPercent) of monthly spend")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }

            Divider()
                .background(Color.white.opacity(0.15))

            VStack(spacing: 7) {
                if entry.categories.isEmpty {
                    Text("No expenses recorded yet.")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(entry.categories.prefix(3)) { item in
                        VStack(spacing: 3) {
                            HStack {
                                Circle()
                                    .fill(Color(hex: item.color))
                                    .frame(width: 6, height: 6)
                                Text(item.name)
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.9))
                                    .lineLimit(1)
                                Spacer()
                                Text(item.amount)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                            }
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.1))
                                    .frame(height: 4)
                                Capsule()
                                    .fill(Color(hex: item.color))
                                    .frame(width: max(8, CGFloat(item.percent) * 140), height: 4)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .widgetURL(URL(string: "artha://insights"))
    }
}

struct ArthaCategoryWidget: Widget {
    let kind: String = "ArthaCategoryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ArthaTimelineProvider()) { entry in
            ArthaCategoryWidgetView(entry: entry)
        }
        .configurationDisplayName("Spending by Category")
        .description("Track your top spending categories with proportional visual analytics.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// =============================================================================
// Widget Bundle (Exposes all 5 Native Widgets)
// =============================================================================
@main
struct ArthaWidgetBundle: WidgetBundle {
    var body: some Widget {
        ArthaSpendWidget()
        ArthaQuickAddWidget()
        ArthaBudgetWidget()
        ArthaLedgerWidget()
        ArthaCategoryWidget()
    }
}
