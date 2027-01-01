import SwiftUI
import LeeoKit

/// 템플릿 선택 화면
struct TemplatesView: View {
    @Environment(\.dismiss) private var dismiss
    var manager: CooldownManager
    
    @State private var selectedCategory: TemplateCategory?
    @State private var addedTemplates: Set<UUID> = []
    /// 무료 한도에 막힌 템플릿. 페이월을 닫고 왔을 때 열렸으면 마저 추가한다.
    @State private var pendingTemplate: CooldownTemplate?
    @State private var showsPaywall = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // 카테고리별 템플릿
                    ForEach(TemplateCategory.allCases, id: \.self) { category in
                        categorySection(category)
                    }
                }
                .padding()
            }
            .leeoDepth(showsPaywall)
            .background(Color(.systemGroupedBackground))
            .sheet(isPresented: $showsPaywall, onDismiss: {
                if let pendingTemplate, manager.canAddItem { addTemplate(pendingTemplate) }
                pendingTemplate = nil
            }) {
                PaywallView(highlight: .plus, reason: "item_limit")
            }
            .navigationTitle("템플릿")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료", systemImage: "checkmark") { dismiss() }
                }
            }
        }
    }
    
    private func categorySection(_ category: TemplateCategory) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(CategoryName.localized(category.rawValue))
                .font(.headline)
            
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                ForEach(category.templates) { template in
                    TemplateCard(
                        template: template,
                        isAdded: addedTemplates.contains(template.id)
                    ) {
                        addTemplate(template)
                    }
                }
            }
        }
    }
    
    private func addTemplate(_ template: CooldownTemplate) {
        // 무료는 다섯 개까지. 여섯 번째는 Plus 페이월.
        guard manager.canAddItem else {
            pendingTemplate = template
            showsPaywall = true
            return
        }
        manager.addFromTemplate(template)
        addedTemplates.insert(template.id)
        
        // 햅틱 피드백 (Vision Pro 에는 진동이 없다)
        #if !os(visionOS)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        #endif
    }
}

struct TemplateCard: View {
    let template: CooldownTemplate
    let isAdded: Bool
    let onAdd: () -> Void
    
    var body: some View {
        Button(action: onAdd) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color(.tertiarySystemBackground))
                        .frame(width: 50, height: 50)
                    
                    if isAdded {
                        Circle()
                            .fill(Color.green.opacity(0.2))
                            .frame(width: 50, height: 50)
                        
                    } else {
                        Text(template.emoji)
                            .font(.title2)
                    }

                    // 추가되면 체크가 튀어나오며 자리 잡는다 (LeeoKit)
                    LeeoPhaseIcon(isAdded ? .done : .idle)
                        .foregroundStyle(.green)
                        .font(.title3)
                }
                
                Text(template.name)
                    .font(.body)
                    .fontWeight(.medium)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                Text(formatCooldown(template.cooldownDuration))
                    .font(.body)
                    .foregroundStyle(.secondary)
                
                if let cost = template.estimatedCost {
                    Text(verbatim: Money.text(cost))
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isAdded ? Color.green : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .disabled(isAdded)
    }
    
    private func formatCooldown(_ duration: TimeInterval) -> String {
        let days = Int(duration / 86400)
        if days >= 30 {
            return String(localized: "\(days / 30)개월")
        } else if days >= 7 {
            return String(localized: "\(days / 7)주")
        } else {
            return String(localized: "\(days)일")
        }
    }
}

#Preview {
    TemplatesView(manager: CooldownManager())
}
