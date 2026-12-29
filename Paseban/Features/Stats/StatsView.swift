import SwiftUI
import SwiftData

@Model
final class UsageRecord {
    var model: String
    var seconds: Double
    var input: Int?
    var output: Int?
    init(_ line: Line) {
        model = line.model
        seconds = line.duration ?? 0
        input = line.input
        output = line.output
    }
}

struct Metrics: View {
    let input: String
    let output: String
    let seconds: Double
    var body: some View {
        HStack(spacing:14) {
            Label(input,systemImage:"arrow.up").accessibilityLabel(Text("Input tokens: \(input)"))
            Label(output,systemImage:"arrow.down").accessibilityLabel(Text("Output tokens: \(output)"))
            Label(Duration.seconds(seconds).formatted(.units(allowed:[.seconds],width:.abbreviated,
                                                               fractionalPart:.show(length:2))),systemImage:"timer")
        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
    }
}

struct StatsView: View {
    @Query private var records: [UsageRecord]
    private var models: [String:[UsageRecord]] { Dictionary(grouping:records, by:\.model) }
    private func mean(_ values: [Int]) -> String {
        guard !values.isEmpty else { return "—" }
        return (Double(values.reduce(0,+))/Double(values.count)).formatted(.number.precision(.fractionLength(1)))
    }
    var body: some View {
        let groups = models
        List {
            Section {
                if groups.isEmpty { Text("Finish a reply to see statistics.") }
                ForEach(groups.keys.sorted(),id:\.self) { name in
                    if let rows = groups[name] {
                        VStack(alignment:.leading,spacing:8) {
                            Text(name).font(.headline)
                            Text("\(rows.count) replies").font(.caption)
                            Metrics(input:mean(rows.compactMap(\.input)),output:mean(rows.compactMap(\.output)),
                                    seconds:rows.reduce(0) { $0 + $1.seconds } / Double(rows.count))
                        }.padding(.vertical,5)
                    }
                }
            } header: { Text("Averages per model") }
            footer: {
                Text("↑ input tokens   ↓ output tokens   ◷ response time. A dash means usage was not reported. Only completed replies count. Comparisons are included.")
            }
        }.navigationTitle("Statistics")
    }
}
