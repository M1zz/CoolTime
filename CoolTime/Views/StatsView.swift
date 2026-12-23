import SwiftUI
import Charts

/// 통계 화면
struct StatsView: View {
    @Environment(\.dismiss) private var dismiss
    var manager: CooldownManager
    /// 시트로 열 때만 완료 버튼을 단다. 아이폰 듀오를 폈을 때 옆 판에 늘 서 있을 때는 닫을 것이 없다.
    var showsDone = true
    @State private var purchases = PurchaseManager.shared
    @State private var showsPaywall = false

    /// 아이템별 · 카테고리별 준수율과 최근 활동 흐름은 Pro. 무료는 흐리게 미리 본다.
    private var insightsLocked: Bool { !purchases.allows(.insights) }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // 전체 요약
                    overallSummary
                    
                    // 참은 기록 — 남긴 사람에게만
                    if !resists.isEmpty { resistCard }

                    // 준수율 차트
                    complianceChart
                        .proLocked(insightsLocked, tier: .pro) { showsPaywall = true }

                    // 카테고리별 통계
                    categoryStats
                        .proLocked(insightsLocked, tier: .pro) { showsPaywall = true }

                    // 최근 활동
                    recentActivity
                        .proLocked(insightsLocked, tier: .pro) { showsPaywall = true }
                    
                    // 개별 아이템 상세
                    itemDetails
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("통계")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showsPaywall) {
                PaywallView(highlight: .pro)
            }
            .toolbar {
                // 기록 내보내기는 무료다.
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: HistoryCSV(items: manager.items),
                              preview: SharePreview("기록 CSV 내보내기")) {
                        Label {
                            Text("기록 CSV 내보내기")
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                    .disabled(manager.items.isEmpty)
                }
                if showsDone {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("완료", systemImage: "checkmark") { dismiss() }
                    }
                }
            }
        }
    }
    
    // MARK: - Overall Summary
    
    private var overallSummary: some View {
        VStack(spacing: 16) {
            // 준수율 링
            ZStack {
                Circle()
                    .stroke(Color(.systemGray5), lineWidth: 12)
                    .frame(width: 120, height: 120)
                
                Circle()
                    .trim(from: 0, to: manager.overallComplianceRate)
                    .stroke(
                        complianceGradient,
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .frame(width: 120, height: 120)
                    .rotationEffect(.degrees(-90))
                    // 시계처럼 위에서 시계 방향으로 찬다. 오른쪽에서 왼쪽으로 쓰는 언어(아랍어)에선 회전이 거꾸로 돌아 아래에서 시작했다
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
                
                VStack(spacing: 4) {
                    Text("\(Int(manager.overallComplianceRate * 100))%")
                        .font(.title)
                        .fontWeight(.bold)
                    
                    Text("전체 준수율")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: 92)
                }
            }
            
            // 요약 통계
            HStack(spacing: 24) {
                StatItem(
                    value: manager.items.count.formatted(),
                    label: String(localized: "총 아이템")
                )
                
                StatItem(
                    value: totalUsageCount.formatted(),
                    label: String(localized: "총 사용")
                )
                
                StatItem(
                    value: totalBreakCount.formatted(),
                    label: String(localized: "깬 횟수")
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
    }
    
    private var complianceGradient: LinearGradient {
        let rate = manager.overallComplianceRate
        let colors: [Color]

        if rate >= 0.8 {
            colors = [Color(red: 0.2, green: 0.7, blue: 0.3), Color(red: 0.0, green: 0.6, blue: 0.6)]
        } else if rate >= 0.5 {
            colors = [Color(red: 0.9, green: 0.6, blue: 0.2), Color(red: 0.95, green: 0.75, blue: 0.3)]
        } else {
            colors = [Color(red: 0.9, green: 0.3, blue: 0.3), Color(red: 0.9, green: 0.5, blue: 0.2)]
        }

        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }
    
    private var totalUsageCount: Int {
        manager.items.reduce(0) { $0 + $1.totalUseCount }
    }
    
    private var totalBreakCount: Int {
        manager.items.reduce(0) { $0 + $1.breakCount }
    }
    
    // MARK: - 참은 기록

    private var resists: [(item: CooldownItem, record: UsageRecord)] {
        manager.items.flatMap { item in item.resists.map { (item, $0) } }.sorted { $0.1.date > $1.1.date }
    }

    private var resistCard: some View {
        let all = resists
        let saved = all.map(\.record).totalCost
        return VStack(alignment: .leading, spacing: 12) {
            Text("참은 기록", comment: "Paywall comparison row and Stats section: times I held off")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LabeledContent("참은 횟수", value: all.count.formatted())
            if saved > 0 {
                LabeledContent("참아서 아낀 돈", value: Money.text(saved))
            }
            Divider()
            ForEach(all.prefix(5), id: \.record.id) { entry in
                HStack {
                    Text(verbatim: "\(entry.item.emoji) \(entry.item.name)")
                        .lineLimit(1)
                    Spacer()
                    Text(entry.record.date, format: .dateTime.month().day())
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.body)
        .monospacedDigit()
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
    }

    // MARK: - Compliance Chart
    
    private var complianceChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("아이템별 준수율")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            
            if #available(iOS 17.0, *) {
                Chart(manager.items.filter { $0.totalUseCount > 0 }) { item in
                    BarMark(
                        x: .value("준수율", item.complianceRate * 100),
                        y: .value("아이템", "\(item.emoji) \(item.name)"),
                        height: .ratio(0.45)
                    )
                    .foregroundStyle(barColor(for: item.complianceRate))
                    // 항목 이름은 막대 바로 위에 직접 단다. 축 글자로 두면 아랍어처럼 키가 큰 글자가 칸 경계선에 걸쳐 막대와 겹쳤다.
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(item.emoji) \(item.name)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(height: CGFloat(manager.items.filter { $0.totalUseCount > 0 }.count) * 44)
                .chartXScale(domain: 0...100)
                .chartYAxis { AxisMarks { _ in AxisGridLine() } }
                // 0→100 눈금은 데이터 축이라 아랍어에서도 왼쪽에서 오른쪽으로 둔다.
                // 뒤집으면 항목 이름이 막대 위가 아니라 막대에 겹쳐 그려졌다.
                .environment(\.layoutDirection, .leftToRight)
            } else {
                // iOS 16 이하 대체 UI
                ForEach(manager.items.filter { $0.totalUseCount > 0 }) { item in
                    HStack {
                        Text("\(item.emoji) \(item.name)")
                            .font(.caption)
                            .frame(width: 100, alignment: .leading)
                        
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Rectangle()
                                    .fill(Color(.systemGray5))
                                    .frame(height: 20)
                                
                                Rectangle()
                                    .fill(barColor(for: item.complianceRate))
                                    .frame(width: geo.size.width * item.complianceRate, height: 20)
                            }
                            .cornerRadius(4)
                        }
                        .frame(height: 20)
                        
                        Text("\(Int(item.complianceRate * 100))%")
                            .font(.caption)
                            .frame(width: 40)
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
    }
    
    private func barColor(for rate: Double) -> Color {
        if rate >= 0.8 { return Color(red: 0.2, green: 0.7, blue: 0.3) }
        if rate >= 0.5 { return Color(red: 0.9, green: 0.6, blue: 0.2) }
        return Color(red: 0.9, green: 0.3, blue: 0.3)
    }
    
    // MARK: - Category Stats
    
    private var categoryStats: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("카테고리별")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            
            ForEach(manager.statsByCategory(), id: \.category) { stat in
                HStack {
                    Text(CategoryName.localized(stat.category))
                        .font(.subheadline)
                    
                    Spacer()
                    
                    Text("\(stat.items)개")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    Text("\(Int(stat.compliance * 100))%")
                        .font(.caption)
                        .foregroundStyle(barColor(for: stat.compliance))
                        .fontWeight(.semibold)
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
    }
    
    // MARK: - Recent Activity
    
    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("최근 활동")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            
            let activity = manager.recentActivity()
            let sortedDates = activity.keys.sorted(by: >).prefix(7)
            
            if sortedDates.isEmpty {
                Text("아직 활동이 없어요")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(sortedDates), id: \.self) { date in
                    HStack {
                        Text(date, style: .date)
                            .font(.caption)
                        
                        Spacer()
                        
                        Text("\(activity[date] ?? 0)회 사용")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
    }
    
    // MARK: - Item Details
    
    private var itemDetails: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("상세 기록")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            
            ForEach(manager.items) { item in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("총 사용")
                            Spacer()
                            Text("\(item.totalUseCount)회")
                        }
                        .font(.caption)
                        
                        HStack {
                            Text("쿨타임 깬 횟수")
                            Spacer()
                            Text("\(item.breakCount)회")
                                .foregroundStyle(item.breakCount > 0 ? .red : .primary)
                        }
                        .font(.caption)
                        
                        // 아이템별 준수율은 Pro (위 차트와 같은 값)
                        if !insightsLocked {
                            HStack {
                                Text("준수율")
                                Spacer()
                                Text("\(Int(item.complianceRate * 100))%")
                                    .foregroundStyle(barColor(for: item.complianceRate))
                            }
                            .font(.caption)
                        }
                        
                        if let cost = item.estimatedCost, item.totalUseCount > 0 {
                            HStack {
                                Text("총 지출 (추정)")
                                Spacer()
                                Text(verbatim: Money.text(cost.saturatingTimes(item.totalUseCount)))
                            }
                            .font(.caption)
                        }
                    }
                    .padding(.vertical, 8)
                } label: {
                    HStack {
                        Text(item.emoji)
                        Text(item.name)
                            .font(.subheadline)
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
    }
}

struct StatItem: View {
    let value: String
    let label: String
    
    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2)
                .fontWeight(.bold)
            
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    StatsView(manager: CooldownManager())
}
