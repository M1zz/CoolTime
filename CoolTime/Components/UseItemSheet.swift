//
//  UseItemSheet.swift
//  CoolTime
//
//  아이템 사용 시트
//

import SwiftUI
import LeeoKit

/// 아이템 사용 확인 시트
struct UseItemSheet: View {
    let item: CooldownItem
    @Binding var isPresented: Bool
    /// 쓰지 않고 참았을 때. 적은 금액이 있으면 함께 넘긴다.
    var onResist: (Int?) -> Void = { _ in }
    let onUse: (String?, Int?) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var note: String = ""
    @State private var actualCost: String = ""
    @FocusState private var isNoteFocused: Bool
    @State private var purchases = PurchaseManager.shared
    @State private var showsPaywall = false
    @State private var hasResisted = false
    /// 참았어요를 누르면 끝까지 올린다. 반만 올라온 높이에서는 오른 합계와 그 아래 제안이 접힌 선 밑이다.
    @State private var detent: PresentationDetent = .medium

    private var isOnCooldown: Bool {
        item.isOnCooldown
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // 아이템 정보
                    itemHeader

                    // 쿨타임 경고 (쿨타임 중일 때)
                    if isOnCooldown {
                        cooldownWarning
                        // 참는 쪽이 먼저 — 시트를 올리지 않아도 보이는 자리
                        resistButton
                        if !item.resists.isEmpty { resistSummary }
                        resistOffer
                    }

                    // 메모 입력
                    noteSection

                    // 실제 비용 입력 (예상 비용이 있을 때)
                    if item.estimatedCost != nil {
                        costSection
                    }

                    useButton

                    if !isOnCooldown {
                        resistButton
                        if !item.resists.isEmpty { resistSummary }
                        resistOffer
                    }
                }
                .padding()
            }
            .background(AppTheme.pageBackground(for: colorScheme))
            .navigationTitle(isOnCooldown ? String(localized: "쿨타임 깨기") : String(localized: "사용하기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소", systemImage: "xmark") {
                        isPresented = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showsPaywall) { PaywallView(highlight: .pro, reason: "after_resist") }
        #if !os(visionOS)   // visionOS 는 26 부터 있고, 기기에 진동도 없다
        .sensoryFeedback(.success, trigger: hasResisted)
        #endif
    }

    // MARK: - Item Header

    private var itemHeader: some View {
        VStack(spacing: 12) {
            Text(item.emoji)
                .font(.system(size: 60))

            Text(item.name)
                .font(.title2)
                .fontWeight(.bold)

            if isOnCooldown {
                HStack(spacing: 4) {
                    Image(systemName: "clock.fill")
                    Text("남은 시간: \(item.remainingCooldown.cooldownFormatted)")
                }
                .font(.body)
                .foregroundStyle(AppTheme.cooldown)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("사용 가능")
                }
                .font(.body)
                .foregroundStyle(AppTheme.ready)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(AppTheme.cardBackground(for: colorScheme))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isOnCooldown
            ? String(localized: "\(item.emoji) \(item.name), 쿨타임 \(item.remainingCooldown.cooldownFormatted) 남음")
            : String(localized: "\(item.emoji) \(item.name), 사용 가능"))
    }

    // MARK: - Cooldown Warning

    private var cooldownWarning: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(AppTheme.warning)

            Text("지금 사용하면 준수율이 낮아집니다")
                .font(.body)
                .fontWeight(.semibold)

            Spacer()
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(AppTheme.warning.opacity(0.15))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(AppTheme.warning.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("경고: 쿨타임 중입니다. 지금 사용하면 준수율이 낮아집니다")
    }

    // MARK: - Note Section

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("메모 (선택)")
                .font(.body)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            TextField("왜 사용하나요?", text: $note, axis: .vertical)
                .textFieldStyle(.plain)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(AppTheme.cardBackground(for: colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(AppTheme.borderColor(for: colorScheme), lineWidth: 1)
                )
                .focused($isNoteFocused)
                .lineLimit(3...5)
        }
    }

    // MARK: - Cost Section

    private var costSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("실제 비용 (선택)")
                    .font(.body)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Spacer()

                if let estimated = item.estimatedCost {
                    Text("예상: \(Money.text(estimated))")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                }
            }

            HStack {
                Text(verbatim: Money.symbol)
                    .foregroundStyle(.secondary)

                TextField("0", text: $actualCost)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(AppTheme.cardBackground(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(AppTheme.borderColor(for: colorScheme), lineWidth: 1)
            )
        }
    }

    // MARK: - 참았어요

    /// 누르면 시트를 닫지 않고 끝까지 올려 아래 합계가 오르는 것을 보여 준다. 한 번 열어 한 번만 남긴다.
    private var resistButton: some View {
        Button {
            onResist(Int(actualCost))
            withAnimation {
                hasResisted = true
                detent = .large
            }
        } label: {
            HStack {
                LeeoPhaseIcon(hasResisted ? .done : .idle, idle: "hand.raised.fill")
                Text("참았어요", comment: "Button and CSV column: I wanted it but held off")
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(AppTheme.ready)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(AppTheme.ready.opacity(0.15))
            )
        }
        .disabled(hasResisted)
    }

    private var resistSummary: some View {
        VStack(spacing: 8) {
            LabeledContent("참은 횟수", value: item.resists.count.formatted())
                .leeoRolling(item.resists.count)
            if item.resists.totalCost > 0 {
                LabeledContent("참아서 아낀 돈", value: Money.text(item.resists.totalCost))
                    .leeoRolling(item.resists.totalCost)
            }
        }
        .font(.body)
        .monospacedDigit()
        .padding(.horizontal, 4)
    }

    /// 막 참은 사람에게만, 그 자리에서 한 번. 참은 것을 아이템별로 돌아보는 길이 Pro 에 있다.
    @ViewBuilder
    private var resistOffer: some View {
        if hasResisted, !purchases.allows(.insights) {
            Button { showsPaywall = true } label: {
                Label {
                    Text("어떤 것을 잘 참는지 아이템별로 보기", comment: "Use sheet, right after logging 'I held off': opens the Pro paywall (per-item stats)")
                } icon: {
                    Image(systemName: "chart.bar.xaxis")
                }
                .font(.body)
                .frame(maxWidth: .infinity)
            }
            .tint(AppTheme.ready)
        }
    }

    // MARK: - Use Button

    private var useButton: some View {
        Button(action: {
            let cost = Int(actualCost)
            onUse(note.isEmpty ? nil : note, cost)
            isPresented = false
        }) {
            HStack {
                Image(systemName: isOnCooldown ? "bolt.fill" : "checkmark")
                Text(isOnCooldown ? String(localized: "쿨타임 깨기") : String(localized: "사용 완료"))
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(AppTheme.onFill)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isOnCooldown ? AppTheme.warningGradient : AppTheme.readyGradient)
            )
        }
        .accessibilityLabel(isOnCooldown ? String(localized: "쿨타임 깨고 사용하기") : String(localized: "사용 완료"))
    }
}

// MARK: - Preview

#Preview {
    UseItemSheet(
        item: CooldownItem(
            name: "커피",
            emoji: "☕️",
            cooldownDuration: .hours(6),
            estimatedCost: 5000,
            category: "음료"
        ),
        isPresented: .constant(true)
    ) { note, cost in
        print("Used with note: \(note ?? "none"), cost: \(cost ?? 0)")
    }
}
