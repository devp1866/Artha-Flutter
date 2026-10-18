import WidgetKit
import SwiftUI

// =============================================================================
// Constants & Keys
// Must match lib/core/services/widget_service.dart
// =============================================================================
let kAppGroupId = "group.com.artha.app"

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
}

// =============================================================================
// Artha Timeline Entry & Provider
// =============================================================================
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
}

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
            ledgerNet: 4200
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ArthaEntry) -> ()) {
        completion(fetchCurrentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ArthaEntry>) -> ()) {
        let entry = fetchCurrentEntry()
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }

    private func fetchCurrentEntry() -> ArthaEntry {
        let shared = UserDefaults(suiteName: kAppGroupId) ?? UserDefaults.standard
        let monthTotalFormatted = shared.string(forKey: WidgetKeys.monthTotalFormatted) ?? "₹0"
        let monthLabel = shared.string(forKey: WidgetKeys.monthLabel) ?? "Current Month"
        let budgetRemainingFormatted = shared.string(forKey: WidgetKeys.budgetRemainingFormatted) ?? "No Budget"
        
        let monthTotalStr = shared.string(forKey: WidgetKeys.monthTotal) ?? "0"
        let monthTotal = Double(monthTotalStr) ?? 0.0
        
        let budgetRemainingStr = shared.string(forKey: WidgetKeys.budgetRemaining)
        let budgetRemaining = budgetRemainingStr != nil ? Double(budgetRemainingStr!) : nil
        
        let ledgerNetFormatted = shared.string(forKey: WidgetKeys.ledgerNetFormatted) ?? "₹0"
        let ledgerStatus = shared.string(forKey: WidgetKeys.ledgerStatus) ?? "All settled up"
        let ledgerReceiveFormatted = shared.string(forKey: WidgetKeys.ledgerReceiveFormatted) ?? "₹0"
        let ledgerPayFormatted = shared.string(forKey: WidgetKeys.ledgerPayFormatted) ?? "₹0"
        let ledgerNetStr = shared.string(forKey: WidgetKeys.ledgerNet) ?? "0"
        let ledgerNet = Double(ledgerNetStr) ?? 0.0
        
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
            ledgerNet: ledgerNet
        )
    }
}

// =============================================================================
// Helper Extensions (Color, Container Background)
// =============================================================================
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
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

                Text("Tap to open deep analytics & category breakdowns.")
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
// 2. ArthaQuickAddWidget (1-Tap Fast Shortcuts)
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
                quickActionSquare(title: "Scan", icon: "camera.viewfinder", color: "10B981", url: "artha://scan")
            }
            HStack(spacing: 8) {
                quickActionSquare(title: "Split", icon: "person.2.fill", color: "3B82F6", url: "artha://add-entry")
                quickActionSquare(title: "Stats", icon: "chart.pie.fill", color: "F59E0B", url: "artha://insights")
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
                Text("QUICK ACTIONS")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(Color(hex: "8B5CF6"))
                Spacer()
                Text("Spent: \(entry.monthTotalFormatted)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
            }

            HStack(spacing: 10) {
                actionPill(title: "Add Expense", icon: "plus", color: "8B5CF6", url: "artha://add-expense")
                actionPill(title: "Scan Receipt", icon: "camera.fill", color: "10B981", url: "artha://scan")
                actionPill(title: "Split Bill", icon: "person.2.fill", color: "3B82F6", url: "artha://add-entry")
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
        .description("Instant shortcuts to add expenses, scan receipts, and split bills.")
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
// Widget Bundle (Exposes all 4 Widgets)
// =============================================================================
@main
struct ArthaWidgetBundle: WidgetBundle {
    var body: some Widget {
        ArthaSpendWidget()
        ArthaQuickAddWidget()
        ArthaBudgetWidget()
        ArthaLedgerWidget()
    }
}
