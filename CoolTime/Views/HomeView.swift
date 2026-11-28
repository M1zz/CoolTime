import SwiftUI
import SwiftData
import LeeoKit

/// 메인 홈 화면
struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var manager = CooldownManager()
    @State private var selectedItem: CooldownItem?
    private let router = CoolTimeRouter.shared
    @State private var showOnboarding = !UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
    @Environment(\.foldLayout) private var fold
    @State private var purchases = PurchaseManager.shared
    /// 잠긴 위젯을 눌러 들어왔을 때(스크린샷 `-screenshotScreen paywall` 도) 띄우는 Pro 페이월.
    @State private var showsProPaywall = false
    /// 할인 배너에서 연 페이월
    @State private var showsSalePaywall = false
    /// 구독 6개월째 · 갱신 7일 전의 구독 졸업 제안.
    @State private var showsGraduation = false

    var body: some View {
        // 아이폰 듀오를 펴면 왼쪽(세로면 아래)에 쿨타임 목록, 오른쪽(위)에 통계가 선다.
        // 접혀 있거나 보통 아이폰이면 `FoldSplitView` 는 목록만 그린다. 지금 화면 그대로.
        FoldSplitView {
            homeStack
        } result: {
            StatsView(manager: manager, showsDone: false)
                .environment(\.foldLayout, .single)
        }
    }

    private var homeStack: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // 알림 권한 배너
                    if manager.notificationPermissionDenied {
                        notificationPermissionBanner
                    }

                    // 요약 카드
                    summarySection

                    // 응원 부탁 — 이미 Pro 를 가진 사람에게만, 쿨타임을 꽤 지켜 왔을 때 드물게(방금 쓰고 돌아온 자리)
                    if purchases.tier == .pro {
                        LeeoTipAskSlot<CoolTimeSpec>(tipJar: CoolTimeTip.tipJar,
                                                     reached: CoolTimeTipMoments.reachedNow(in: manager.items))
                    }

                    // 검색 바 (아이템이 있을 때만)
                    if !manager.items.isEmpty {
                        searchBar
                    }

                    // 사용 가능한 아이템들
                    if !displayedAvailableItems.isEmpty {
                        availableSection
                    }

                    // 쿨타임 중인 아이템들
                    if !displayedOnCooldownItems.isEmpty {
                        cooldownSection
                    }

                    // 검색 결과 없음
                    if !manager.searchText.isEmpty && displayedAvailableItems.isEmpty && displayedOnCooldownItems.isEmpty {
                        noSearchResultsView
                    }

                    // 빈 상태
                    if manager.items.isEmpty {
                        emptyState
                    }
                }
                .padding()
            }
            .background(AppTheme.pageBackground(for: colorScheme))
            .navigationTitle("쿨타임")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    // 펼친 화면에서는 통계가 늘 옆 판에 서 있으므로 여는 버튼이 필요 없다.
                    if !fold.isUnfolded {
                        Button(action: { manager.showingStats = true }) {
                            Image(systemName: "chart.bar.fill")
                                .foregroundStyle(AppTheme.cooldown)
                        }
                        .accessibilityLabel("통계 보기")
                    }

                    Button(action: { manager.showingSettings = true }) {
                        Image(systemName: "gearshape.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("설정")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: { manager.showingTemplates = true }) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(AppTheme.warning)
                    }
                    .accessibilityLabel("템플릿에서 추가")

                    Button(action: { manager.showingAddSheet = true }) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(AppTheme.ready)
                    }
                    .accessibilityLabel("새 쿨타임 추가")
                }
            }
            .sheet(isPresented: $manager.showingAddSheet) {
                AddItemView(manager: manager)
            }
            .sheet(isPresented: $manager.showingTemplates) {
                TemplatesView(manager: manager)
            }
            .sheet(isPresented: $manager.showingStats) {
                StatsView(manager: manager)
            }
            .sheet(isPresented: $manager.showingSettings) {
                SettingsView()
            }
            .sheet(item: $selectedItem) { item in
                UseItemSheet(item: item, isPresented: .init(
                    get: { selectedItem != nil },
                    set: { if !$0 { selectedItem = nil } }
                )) { note, cost in
                    manager.useItem(item, note: note, actualCost: cost)
                    CoolTimeLibrary.donateUse(of: item)
                }
            }
            // 할인 기간이면 앱을 연 뒤 한 번 할인 배너를 띄운다. 단추는 요금제를 연다 (LeeoKit).
            .leeoSaleBanner { showsSalePaywall = true }
            .sheet(isPresented: $showsSalePaywall) { PaywallView() }
            .sheet(isPresented: $showsProPaywall) {
                PaywallView(highlight: .pro)
            }
            .sheet(isPresented: $showsGraduation) {
                LeeoGraduationOfferView(graduate: purchases.product(ProEntitlement.graduateID)) {
                    await purchases.didGraduate()
                }
            }
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingView(isPresented: $showOnboarding)
                    .foldConfined()
            }
        }
        .onAppear {
            manager.setModelContext(modelContext)
            #if DEBUG
            openScreenshotScreen()
            #endif
        }
        // 잠긴 위젯(Pro 아님)을 누르면 여기로 온다 (→ SharedData.swift 의 CoolTimeWidgetLink)
        .onOpenURL { url in
            if url == CoolTimeWidgetLink.paywall, !purchases.allows(.widgets) { showsProPaywall = true }
        }
        // 구독 졸업: 6개월째와 갱신 7일 전에 한 번씩. 영수증을 읽고 난 뒤에 본다.
        .onChange(of: purchases.graduationIsDue) { _, due in
            guard due, !showOnboarding else { return }
            purchases.markGraduationOffered()
            showsGraduation = true
        }
        // Spotlight · Siri 에서 누른 항목을 연다 (→ CoolTimeIntents.swift)
        .task(id: router.openItemID) {
            guard let id = router.openItemID else { return }
            router.openItemID = nil
            manager.fetchItems()
            selectedItem = manager.items.first { $0.id == id }
        }
    }

    #if DEBUG
    /// 스크린샷 캡처용 — `-screenshotScreen` 에 적힌 화면을 연다 (CoolTimeApp.swift 의 ScreenshotSeed).
    private func openScreenshotScreen() {
        guard let screen = ScreenshotSeed.screen else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            switch screen {
            case "break": selectedItem = manager.onCooldownItems.first { $0.emoji == "👕" }
            case "stats": manager.showingStats = true
            case "templates": manager.showingTemplates = true
            case "paywall": showsProPaywall = true
            default: break
            }
        }
    }
    #endif

    // MARK: - Computed Properties

    private var displayedAvailableItems: [CooldownItem] {
        manager.searchText.isEmpty ? manager.availableItems : manager.filteredAvailableItems
    }

    private var displayedOnCooldownItems: [CooldownItem] {
        manager.searchText.isEmpty ? manager.onCooldownItems : manager.filteredOnCooldownItems
    }

    // MARK: - Notification Permission Banner

    private var notificationPermissionBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.slash.fill")
                .font(.title2)
                .foregroundStyle(AppTheme.warning)

            VStack(alignment: .leading, spacing: 2) {
                Text("알림이 꺼져있어요")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text("쿨타임 종료 알림을 받으려면 설정에서 켜주세요")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: { manager.openNotificationSettings() }) {
                Text("설정")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(AppTheme.onFill)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(AppTheme.warning))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(AppTheme.cardBackground(for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(AppTheme.warning.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("알림이 꺼져있습니다. 설정 버튼을 눌러 알림을 켜세요")
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("아이템 검색...", text: $manager.searchText)
                .textFieldStyle(.plain)

            if !manager.searchText.isEmpty {
                Button(action: { manager.searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("검색어 지우기")
            }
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

    // MARK: - Summary Section

    /// 두 칸씩 놓는 줄. 아주 큰 글자에서는 반 폭에 숫자가 안 들어가 한 칸씩 세운다.
    private var summaryRow: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    private var summarySection: some View {
        VStack(spacing: 12) {
            summaryRow {
                SummaryCard(
                    title: String(localized: "준수율"),
                    value: "\(Int(manager.overallComplianceRate * 100).formatted())%",
                    icon: "checkmark.shield.fill",
                    color: AppTheme.complianceColor(for: manager.overallComplianceRate),
                    colorScheme: colorScheme
                )
                .accessibilityLabel("준수율 \(Int(manager.overallComplianceRate * 100))퍼센트")

                SummaryCard(
                    title: String(localized: "예상 절약"),
                    value: "₩\(manager.monthlySavings.formatted())",
                    icon: "wonsign.circle.fill",
                    color: AppTheme.ready,
                    colorScheme: colorScheme
                )
                .accessibilityLabel("이번 달 예상 절약 금액 \(manager.monthlySavings)원")
            }

            summaryRow {
                SummaryCard(
                    title: String(localized: "사용 가능"),
                    value: String(localized: "\(manager.availableItems.count)개"),
                    icon: "checkmark.circle.fill",
                    color: AppTheme.ready,
                    colorScheme: colorScheme
                )
                .accessibilityLabel("사용 가능한 아이템 \(manager.availableItems.count)개")

                SummaryCard(
                    title: String(localized: "쿨타임 중"),
                    value: String(localized: "\(manager.onCooldownItems.count)개"),
                    icon: "clock.fill",
                    color: AppTheme.cooldown,
                    colorScheme: colorScheme
                )
                .accessibilityLabel("쿨타임 중인 아이템 \(manager.onCooldownItems.count)개")
            }
        }
    }

    // MARK: - Available Section

    private var availableSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.headline)
                    .foregroundStyle(AppTheme.ready)
                Text("사용 가능")
                    .font(.headline)
                    .fontWeight(.bold)

                Spacer()

                Text("\(displayedAvailableItems.count)")
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(AppTheme.onFill)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(AppTheme.ready))
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("사용 가능 \(displayedAvailableItems.count)개")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(displayedAvailableItems) { item in
                        ItemCardCompact(item: item) {
                            selectedItem = item
                        }
                        .accessibilityLabel("\(item.emoji) \(item.name), 사용 가능")
                        .accessibilityHint("탭하여 사용하기")
                    }
                }
            }
        }
    }

    // MARK: - Cooldown Section

    private var cooldownSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "clock.fill")
                    .font(.headline)
                    .foregroundStyle(AppTheme.cooldown)
                Text("쿨타임 중")
                    .font(.headline)
                    .fontWeight(.bold)

                Spacer()

                Text("\(displayedOnCooldownItems.count)")
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(AppTheme.onFill)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(AppTheme.cooldown))
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("쿨타임 중 \(displayedOnCooldownItems.count)개")

            LazyVStack(spacing: 12) {
                ForEach(displayedOnCooldownItems) { item in
                    ItemCard(
                        item: item,
                        onUse: { selectedItem = item },
                        onBreak: { selectedItem = item }
                    )
                    .contextMenu {
                        Button(role: .destructive) {
                            manager.deleteItem(item)
                        } label: {
                            Label("삭제", systemImage: "trash")
                        }

                        Button {
                            manager.resetCooldown(item)
                        } label: {
                            Label("쿨타임 리셋", systemImage: "arrow.counterclockwise")
                        }
                    }
                    .accessibilityLabel("\(item.emoji) \(item.name), 쿨타임 \(item.remainingCooldown.cooldownFormatted) 남음")
                    .accessibilityHint("탭하여 쿨타임 깨기, 길게 눌러 더 많은 옵션")
                }
            }
        }
    }

    // MARK: - No Search Results

    private var noSearchResultsView: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 50))
                .foregroundStyle(.secondary)

            Text("'\(manager.searchText)' 검색 결과 없음")
                .font(.headline)
                .foregroundStyle(.secondary)

            Text("다른 키워드로 검색해보세요")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 40)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("검색 결과 없음")
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "sparkles")
                .font(.system(size: 70))
                .foregroundStyle(AppTheme.readyGradient)

            Text("아직 쿨타임이 없어요")
                .font(.title2)
                .fontWeight(.bold)

            Text("템플릿에서 추가하거나\n직접 만들어보세요")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button(action: { manager.showingTemplates = true }) {
                    HStack {
                        Image(systemName: "sparkles")
                        Text("템플릿")
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(AppTheme.warning)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        Capsule()
                            .stroke(AppTheme.warning, lineWidth: 2)
                    )
                }

                Button(action: { manager.showingAddSheet = true }) {
                    HStack {
                        Image(systemName: "plus")
                        Text("직접 추가")
                    }
                    .appGradientButtonStyle()
                }
            }
        }
        .padding(.vertical, 60)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("아직 쿨타임이 없습니다. 템플릿에서 추가하거나 직접 만들어보세요")
    }
}

// MARK: - Summary Card

struct SummaryCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    let colorScheme: ColorScheme

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }

            Spacer()

            Image(systemName: icon)
                .font(.title)
                .fontWeight(.semibold)
                .foregroundStyle(color)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(AppTheme.cardBackground(for: colorScheme))
                .shadow(
                    color: AppTheme.shadowColor(for: colorScheme),
                    radius: 8,
                    y: 4
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(color.opacity(0.4), lineWidth: 1.5)
        )
    }
}

// MARK: - Settings View

/// 설정 화면 (개발자 문의 포함)
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var purchases = PurchaseManager.shared
    @State private var showsPaywall = false
    @State private var showsGraduation = false
    @State private var showsManageSubscription = false

    var body: some View {
        NavigationStack {
            Form {
                planSection
                DeveloperContactSection()
                Section {
                    LeeoSupportSection<CoolTimeSpec>()
                } header: {
                    Text("지원")
                }
                Section {
                    NavigationLink(LeeoRoadmapText.entry) { RoadmapScreen() }
                    LeeoShareAppLink<CoolTimeSpec>()
                    LeeoTipJarLink<CoolTimeSpec>(tipJar: CoolTimeTip.tipJar)
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료", systemImage: "checkmark") { dismiss() }
                }
            }
            .sheet(isPresented: $showsPaywall) { PaywallView() }
            .sheet(isPresented: $showsGraduation) {
                LeeoGraduationOfferView(graduate: purchases.product(ProEntitlement.graduateID)) {
                    await purchases.didGraduate()
                }
            }
            .manageSubscriptionsSheet(isPresented: $showsManageSubscription)
        }
    }

    /// 쿨타임 Plus · Pro. 구독 중이면 구독 관리와 '평생으로 바꾸기' 가 늘 아래에 선다.
    private var planSection: some View {
        Section {
            Button {
                showsPaywall = true
            } label: {
                HStack {
                    Label {
                        Text("쿨타임 Plus · Pro")
                    } icon: {
                        Image(systemName: "sparkles")
                    }
                    Spacer()
                    Text(verbatim: purchases.tier.title)
                        .foregroundStyle(.secondary)
                }
            }
            if purchases.subscription != nil {
                Button(LeeoLadderText.manageSubscription) { showsManageSubscription = true }
                if purchases.product(ProEntitlement.graduateID) != nil {
                    Button(LeeoLadderText.switchToLifetimeEntry) { showsGraduation = true }
                }
            }
        }
    }
}

// MARK: - 개발자 문의
struct DeveloperContactSection: View {
    var body: some View {
        Section {
            Link(destination: URL(string: "mailto:leeo@kakao.com")!) {
                Label("이메일로 문의하기", systemImage: "envelope")
            }
            Link(destination: URL(string: "https://instagram.com/lee25_ios")!) {
                Label("인스타그램 DM (@lee25_ios)", systemImage: "paperplane")
            }
        } header: {
            Text("개발자에게 문의")
        } footer: {
            Text("버그 제보와 기능 제안을 환영합니다.")
        }
    }
}

// MARK: - Preview

#Preview {
    HomeView()
        .modelContainer(for: CooldownItem.self, inMemory: true)
}
