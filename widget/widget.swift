//
//  widget.swift
//  CoolTime Widget
//
//  Created by Leeo on 12/1/25.
//

import WidgetKit
import SwiftUI

// MARK: - Timeline Provider

struct CoolTimeProvider: TimelineProvider {
    func placeholder(in context: Context) -> CoolTimeEntry {
        CoolTimeEntry(date: Date(), items: [], stats: WidgetStats())
    }

    func getSnapshot(in context: Context, completion: @escaping (CoolTimeEntry) -> Void) {
        let items = WidgetDataStore.loadItems()
        let stats = WidgetDataStore.loadStats()
        let entry = CoolTimeEntry(date: Date(), items: items, stats: stats)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CoolTimeEntry>) -> Void) {
        let items = WidgetDataStore.loadItems()
        let stats = WidgetDataStore.loadStats()

        var entries: [CoolTimeEntry] = []
        let currentDate = Date()

        // 매 분마다 업데이트
        for minuteOffset in 0..<60 {
            let entryDate = Calendar.current.date(byAdding: .minute, value: minuteOffset, to: currentDate)!
            let entry = CoolTimeEntry(date: entryDate, items: items, stats: stats)
            entries.append(entry)
        }

        let timeline = Timeline(entries: entries, policy: .atEnd)
        completion(timeline)
    }
}

// MARK: - Timeline Entry

struct CoolTimeEntry: TimelineEntry {
    let date: Date
    let items: [WidgetCooldownItem]
    let stats: WidgetStats

    var availableItems: [WidgetCooldownItem] {
        items.filter { !$0.isOnCooldown }
    }

    var onCooldownItems: [WidgetCooldownItem] {
        items.filter { $0.isOnCooldown }.sorted { $0.remainingCooldown < $1.remainingCooldown }
    }

    var nextAvailable: WidgetCooldownItem? {
        onCooldownItems.first
    }
}

// MARK: - 글자 크기
// 위젯의 모든 글은 본문 크기 이상이다. 자리가 정해져 있어 글자 크기 설정을 따라 더 커지면 잘리므로
// 기본 크기에 묶어 두고, 다 들어가지 않는 정보는 줄이지 않고 뺀다.

private let readyColor = Color(red: 0.2, green: 0.7, blue: 0.3)
private let cooldownColor = Color(red: 0.3, green: 0.5, blue: 0.9)

private extension View {
    func widgetText() -> some View { dynamicTypeSize(.large) }
}

// MARK: - Small Widget View

struct SmallWidgetView: View {
    let entry: CoolTimeEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // 헤더
            HStack {
                Text("쿨타임")
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "clock.fill")
                    .foregroundStyle(cooldownColor)
            }

            Spacer(minLength: 0)

            if let next = entry.nextAvailable {
                // 가장 먼저 끝나는 것: 남은 시간이 주인공
                Text(verbatim: "\(next.emoji) \(next.name)")
                    .font(.body)
                    .lineLimit(1)

                Text(next.remainingCooldown.widgetFormatted)
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundStyle(cooldownColor)
                    .lineLimit(1)
            } else if entry.availableItems.isEmpty && entry.items.isEmpty {
                // 아이템 없음
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text("아이템 추가")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // 모두 사용 가능
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(readyColor)
                    // 단위가 긴 언어에서는 숫자만
                    ViewThatFits(in: .horizontal) {
                        Text("\(entry.availableItems.count)개")
                        Text(verbatim: "\(entry.availableItems.count)")
                    }
                    .lineLimit(1)
                }
                .font(.title2.weight(.bold))

                Text("모두 사용 가능!")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(readyColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetText()
    }
}

// MARK: - Medium Widget View

struct MediumWidgetView: View {
    let entry: CoolTimeEntry

    var body: some View {
        HStack(spacing: 14) {
            // 왼쪽: 지금 쓸 수 있는 수 하나
            VStack(alignment: .leading, spacing: 0) {
                Text("쿨타임")
                    .font(.headline)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Text(entry.availableItems.count.formatted())
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(readyColor)
                    .lineLimit(1)

                Text("사용 가능")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)

            Divider()

            // 오른쪽: 쿨타임 목록
            VStack(alignment: .leading, spacing: 4) {
                if entry.onCooldownItems.isEmpty {
                    VStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.title2)
                        Text("모두 사용 가능!")
                            .font(.body.weight(.medium))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(readyColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ForEach(entry.onCooldownItems.prefix(3)) { item in
                        HStack(spacing: 6) {
                            Text(verbatim: "\(item.emoji) \(item.name)")
                                .font(.body)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            Text(item.remainingCooldown.widgetFormatted)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(cooldownColor)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }

                    if entry.onCooldownItems.count > 3 {
                        Text("+\(entry.onCooldownItems.count - 3)개 더")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .widgetText()
    }
}

// MARK: - Large Widget View

struct LargeWidgetView: View {
    let entry: CoolTimeEntry

    /// 쓸 수 있는 것이 함께 보일 때는 네 줄, 없으면 다섯 줄까지 들어간다
    private var cooldownRows: Int { entry.availableItems.isEmpty ? 5 : 4 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 헤더
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("쿨타임")
                        .font(.title2.weight(.bold))
                        .lineLimit(1)

                    if entry.stats.monthlySavings > 0 {
                        Text("이번 달 \(Money.text(entry.stats.monthlySavings)) 절약")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 8)

                // 준수율 원
                ZStack {
                    Circle()
                        .stroke(Color(.systemGray5), lineWidth: 4)

                    Circle()
                        .trim(from: 0, to: entry.stats.complianceRate)
                        .stroke(readyColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        // 시계처럼 위에서 시계 방향으로 찬다. 오른쪽에서 왼쪽으로 쓰는 언어(아랍어)에선 회전이 거꾸로 돌아 아래에서 시작했다
                        .environment(\.layoutDirection, .leftToRight)

                    Text("\(Int(entry.stats.complianceRate * 100))%")
                        .font(.body.weight(.bold))
                        .lineLimit(1)
                        .fixedSize()
                }
                .frame(width: 62, height: 62)
            }

            Divider()

            // 사용 가능 섹션: 이름은 빼고 그림만 한 줄로
            if !entry.availableItems.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(readyColor)
                        Text("사용 가능")
                            .font(.headline)
                            .lineLimit(1)
                    }

                    Text(verbatim: entry.availableItems.prefix(8).map(\.emoji).joined(separator: " "))
                        .font(.title2)
                        .lineLimit(1)
                }
            }

            // 쿨타임 중 섹션
            if !entry.onCooldownItems.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "clock.fill")
                            .foregroundStyle(cooldownColor)
                        Text("쿨타임 중")
                            .font(.headline)
                            .lineLimit(1)
                    }

                    ForEach(entry.onCooldownItems.prefix(cooldownRows)) { item in
                        VStack(spacing: 2) {
                            HStack(spacing: 6) {
                                Text(verbatim: "\(item.emoji) \(item.name)")
                                    .font(.body)
                                    .lineLimit(1)

                                Spacer(minLength: 4)

                                Text(item.remainingCooldown.widgetFormatted)
                                    .font(.body.weight(.bold))
                                    .foregroundStyle(cooldownColor)
                                    .lineLimit(1)
                                    .fixedSize()
                            }

                            // 프로그레스 바
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color(.systemGray5))

                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(cooldownColor)
                                        .frame(width: geo.size.width * item.cooldownProgress)
                                }
                            }
                            .frame(height: 4)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .widgetText()
    }
}

// MARK: - Widget Entry View

struct CoolTimeWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: CoolTimeProvider.Entry

    var body: some View {
        // 위젯은 Pro. 잠겼으면 무엇이 잠겼는지 말하고, 누르면 앱의 페이월로 간다.
        if !WidgetDataStore.unlocksWidget {
            LockedWidgetView()
        } else {
            unlocked
        }
    }

    @ViewBuilder
    private var unlocked: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(entry: entry)
        case .systemMedium:
            MediumWidgetView(entry: entry)
        case .systemLarge:
            LargeWidgetView(entry: entry)
        default:
            SmallWidgetView(entry: entry)
        }
    }
}

// MARK: - Main Widget

struct CoolTimeWidget: Widget {
    let kind: String = "CoolTimeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CoolTimeProvider()) { entry in
            CoolTimeWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("쿨타임")
        .description("쿨타임 현황을 한눈에 확인하세요")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Accessory Widget (잠금화면)

struct CoolTimeAccessoryProvider: TimelineProvider {
    func placeholder(in context: Context) -> CoolTimeAccessoryEntry {
        CoolTimeAccessoryEntry(date: Date(), nextItem: nil, availableCount: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (CoolTimeAccessoryEntry) -> Void) {
        let items = WidgetDataStore.loadItems()
        let onCooldown = items.filter { $0.isOnCooldown }.sorted { $0.remainingCooldown < $1.remainingCooldown }
        let available = items.filter { !$0.isOnCooldown }

        let entry = CoolTimeAccessoryEntry(
            date: Date(),
            nextItem: onCooldown.first,
            availableCount: available.count
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CoolTimeAccessoryEntry>) -> Void) {
        let items = WidgetDataStore.loadItems()
        let onCooldown = items.filter { $0.isOnCooldown }.sorted { $0.remainingCooldown < $1.remainingCooldown }
        let available = items.filter { !$0.isOnCooldown }

        var entries: [CoolTimeAccessoryEntry] = []
        let currentDate = Date()

        for minuteOffset in 0..<30 {
            let entryDate = Calendar.current.date(byAdding: .minute, value: minuteOffset, to: currentDate)!
            let entry = CoolTimeAccessoryEntry(
                date: entryDate,
                nextItem: onCooldown.first,
                availableCount: available.count
            )
            entries.append(entry)
        }

        let timeline = Timeline(entries: entries, policy: .atEnd)
        completion(timeline)
    }
}

struct CoolTimeAccessoryEntry: TimelineEntry {
    let date: Date
    let nextItem: WidgetCooldownItem?
    let availableCount: Int
}

struct CoolTimeAccessoryWidget: Widget {
    let kind: String = "CoolTimeAccessoryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CoolTimeAccessoryProvider()) { entry in
            CoolTimeAccessoryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("쿨타임")
        .description("다음 쿨타임 종료 시간")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct CoolTimeAccessoryView: View {
    @Environment(\.widgetFamily) var family
    let entry: CoolTimeAccessoryEntry

    var body: some View {
        if !WidgetDataStore.unlocksWidget {
            LockedWidgetView()
        } else {
            unlocked
        }
    }

    @ViewBuilder
    private var unlocked: some View {
        switch family {
        case .accessoryCircular:
            circularView
        case .accessoryRectangular:
            rectangularView
        case .accessoryInline:
            inlineView
        default:
            circularView
        }
    }

    // 동그라미: 글자 크기는 시스템이 정하는 자리라 글꼴을 따로 주지 않는다. 남은 시간 하나만 둔다
    private var circularView: some View {
        ZStack {
            if let item = entry.nextItem {
                // 프로그레스 링
                Circle()
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 4)

                Circle()
                    .trim(from: 0, to: item.cooldownProgress)
                    .stroke(Color.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    // 시계처럼 위에서 시계 방향으로 찬다. 오른쪽에서 왼쪽으로 쓰는 언어(아랍어)에선 회전이 거꾸로 돌아 아래에서 시작했다
                    .environment(\.layoutDirection, .leftToRight)

                // 단위가 긴 언어에서는 숫자와 단위가 두 줄로 접힌다
                Text(item.remainingCooldown.widgetFormatted)
                    .fontWeight(.bold)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 6)
            } else {
                VStack(spacing: 0) {
                    Image(systemName: "checkmark")
                    Text("\(entry.availableCount)")
                        .fontWeight(.bold)
                }
            }
        }
    }

    private var rectangularView: some View {
        HStack(spacing: 8) {
            if let item = entry.nextItem {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: "\(item.emoji) \(item.name)")
                        .font(.body)
                        .lineLimit(1)

                    Text(item.remainingCooldown.widgetFormatted)
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .lineLimit(1)
                }
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)

                VStack(alignment: .leading, spacing: 0) {
                    Text("모두 사용 가능")
                        .font(.headline)
                        .lineLimit(1)

                    Text("\(entry.availableCount)개 아이템")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .dynamicTypeSize(.large)
    }

    private var inlineView: some View {
        if let item = entry.nextItem {
            Text("\(item.emoji) \(item.name) \(item.remainingCooldown.widgetFormatted)")
        } else {
            Text("✅ \(entry.availableCount)개 사용 가능")
        }
    }
}

// MARK: - 잠긴 위젯 (Pro 아님)

/// "Pro에서 열려요". 누르면 앱이 Pro 페이월을 띄운다.
struct LockedWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                Label {
                    Text("Pro에서 열려요")
                } icon: {
                    Image(systemName: "lock.fill")
                }
            case .accessoryCircular:
                Image(systemName: "lock.fill")
                    .accessibilityLabel(Text("Pro에서 열려요"))
            case .accessoryRectangular:
                Label {
                    Text("Pro에서 열려요")
                        .font(.headline)
                } icon: {
                    Image(systemName: "lock.fill")
                }
            default:
                VStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("Pro에서 열려요")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .widgetURL(CoolTimeWidgetLink.paywall)
    }
}

// MARK: - Preview

#Preview(as: .systemSmall) {
    CoolTimeWidget()
} timeline: {
    CoolTimeEntry(date: .now, items: [], stats: WidgetStats())
}

#Preview(as: .systemMedium) {
    CoolTimeWidget()
} timeline: {
    CoolTimeEntry(date: .now, items: [], stats: WidgetStats())
}

#Preview(as: .systemLarge) {
    CoolTimeWidget()
} timeline: {
    CoolTimeEntry(date: .now, items: [], stats: WidgetStats())
}
