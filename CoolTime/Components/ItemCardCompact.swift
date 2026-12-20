//
//  ItemCardCompact.swift
//  CoolTime
//
//  사용 가능한 아이템용 컴팩트 카드
//

import SwiftUI
import LeeoKit

/// 사용 가능한 아이템을 위한 컴팩트 카드
struct ItemCardCompact: View {
    let item: CooldownItem
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var useLabel: some View {
        Text("사용")
            .font(.caption)
            .fontWeight(.semibold)
            .lineLimit(1)
            .fixedSize()
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                // 이모지
                Text(item.emoji)
                    .font(.system(size: 36))

                // 이름
                // 띄어쓰기 없는 긴 이름은 글자 중간에서 끊긴다 — 작은 글씨로 한 줄에 들어가면 그렇게, 안 되면 두 줄.
                ViewThatFits(in: .horizontal) {
                    Text(item.name).lineLimit(1)
                    Text(item.name).font(.caption).lineLimit(1)
                    Text(item.name)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                }
                .font(.subheadline)
                .fontWeight(.semibold)

                // 예상 비용 (있을 때만)
                if let cost = item.estimatedCost {
                    Text(verbatim: Money.text(cost))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // 사용 버튼
                // 말이 긴 언어(러시아어 "Использовать")는 카드 폭에 안 들어간다 — 글만, 그래도 안 되면 체크만 둔다.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.caption)
                        useLabel
                    }
                    useLabel
                    Image(systemName: "checkmark")
                        .font(.caption)
                        .fontWeight(.bold)
                }
                .foregroundStyle(AppTheme.onFill)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(AppTheme.readyGradient)
                )
            }
            .padding(16)
            .frame(width: 120)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(AppTheme.cardBackground(for: colorScheme))
                    .shadow(
                        color: AppTheme.shadowColor(for: colorScheme, isActive: true, activeColor: AppTheme.ready),
                        radius: 8,
                        y: 4
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(AppTheme.ready.opacity(0.3), lineWidth: 1.5)
            )
            // 다 기다려서 풀린 아이템은 빛이 한 줄 훑고 지나간다 (LeeoKit 효과).
            .leeoShine(item.lastUsedDate != nil, every: 5)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

#Preview {
    HStack(spacing: 12) {
        ItemCardCompact(
            item: CooldownItem(
                name: "커피",
                emoji: "☕️",
                cooldownDuration: .hours(6),
                estimatedCost: 5000,
                category: "음료"
            )
        ) {
            print("Tapped")
        }

        ItemCardCompact(
            item: CooldownItem(
                name: "배달음식",
                emoji: "🍕",
                cooldownDuration: .days(3),
                estimatedCost: 25000,
                category: "음식"
            )
        ) {
            print("Tapped")
        }
    }
    .padding()
}
