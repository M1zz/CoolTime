import SwiftUI
import SwiftData
import LeeoKit

/// 메인 홈 화면
struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL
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

                    // 요약 카드 (아이템이 있을 때만 — 없으면 0 만 늘어선다)
                    if !manager.items.isEmpty {
                        VStack(alignment: .trailing, spacing: 10) {
                            summarySection
                            if manager.monthlySavings > 0 { retireLink }
                        }
                    }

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
                .frame(maxWidth: .infinity)
                .padding()
            }
            // 피사계 심도: 시트가 뜬 동안 목록이 뒤로 물러난다. 남은 시간이 매초 바뀌어도 다시 재생되지 않는다.
            .leeoDepth(isSheetUp)
            .background(AppTheme.pageBackground(for: colorScheme))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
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
                ), onResist: { manager.resistItem(item, cost: $0) }) { note, cost in
                    manager.useItem(item, note: note, actualCost: cost)
                    CoolTimeLibrary.donateUse(of: item)
                }
            }
            // 할인 기간이면 앱을 연 뒤 한 번 할인 배너를 띄운다. 단추는 요금제를 연다 (LeeoKit).
            .leeoSaleBanner { showsSalePaywall = true }
            .sheet(isPresented: $showsSalePaywall) { PaywallView(reason: "sale") }
            .sheet(isPresented: $showsProPaywall) {
                PaywallView(highlight: .pro, reason: "widget")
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

    /// 홈 위로 시트(추가 · 템플릿 · 통계 · 설정 · 사용하기)가 떠 있는가.
    private var isSheetUp: Bool {
        manager.showingAddSheet || manager.showingTemplates || manager.showingStats || manager.showingSettings || selectedItem != nil
    }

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
                    .font(.body)
                    .fontWeight(.semibold)

                Text("쿨타임 종료 알림을 받으려면 설정에서 켜주세요")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: { manager.openNotificationSettings() }) {
                Text("설정")
                    .font(.body)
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

    /// 두 칸씩 놓는 줄(요약 카드 · 빈 화면 단추). 아주 큰 글자에서는 반 폭에 글이 안 들어가 한 칸씩 세운다.
    private var pairRow: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    private var summarySection: some View {
        pairRow {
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
                value: Money.text(manager.monthlySavings),
                icon: Money.code == "KRW" ? "wonsign.circle.fill" : "banknote.fill",
                color: AppTheme.ready,
                colorScheme: colorScheme
            )
            .accessibilityLabel("이번 달 예상 절약 금액 \(Money.text(manager.monthlySavings))")
        }
    }

    /// 아낀 돈을 퇴사각으로 넘긴다. 퇴사각이 이 금액을 매달 더 모으면 퇴사일이 얼마나 빨라지는지 보여 준다.
    /// 퇴사각이 없으면 App Store 의 퇴사각 페이지를 연다.
    private var retireLink: some View {
        Button {
            guard let url = URL(string: "firetracker://handoff/savings?monthly=\(manager.monthlySavings)"),
                  let store = URL(string: "https://apps.apple.com/app/id6779654854") else { return }
            openURL(url) { opened in
                if !opened { openURL(store) }
            }
        } label: {
            HStack(spacing: 4) {
                Text("퇴사각에서 이 돈이 퇴사를 얼마나 앞당기는지 보기")
                    .multilineTextAlignment(.trailing)
                Image(systemName: "arrow.up.forward")
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(AppTheme.ready)
        }
        .buttonStyle(.plain)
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
                    .font(.body)
                    .fontWeight(.bold)
                    .foregroundStyle(AppTheme.onFill)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(AppTheme.ready))
                    .leeoRolling(displayedAvailableItems.count)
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
                        .contextMenu { deleteButton(item) }
                        .accessibilityLabel("\(item.emoji) \(item.name), 사용 가능")
                        .accessibilityHint("탭하여 사용하기")
                    }
                }
            }
        }
    }

    private func deleteButton(_ item: CooldownItem) -> some View {
        Button(role: .destructive) {
            manager.deleteItem(item)
        } label: {
            Label("삭제", systemImage: "trash")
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
                    .font(.body)
                    .fontWeight(.bold)
                    .foregroundStyle(AppTheme.onFill)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(AppTheme.cooldown))
                    .leeoRolling(displayedOnCooldownItems.count)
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
                        deleteButton(item)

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

            pairRow {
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
                    .font(.body)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Text(value)
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .leeoRolling(value)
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

/// 설정 화면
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
                Section {
                    LeeoSupportSection<CoolTimeSpec>()
                } header: {
                    Text("지원")
                }
                Section {
                    NavigationLink(LeeoRoadmapText.entry) { RoadmapScreen() }
                    LeeoShareAppLink<CoolTimeSpec>()
                }
            }
            .leeoDepth(showsPaywall || showsGraduation)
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

    /// 요금제와 응원: 쿨타임 Plus · Pro → 내 회원 카드 → 개발자 응원하기 → 선물하기.
    /// 구독 중이면 구독 관리와 '평생으로 바꾸기' 가 요금제 줄 아래에 늘 선다.
    private var planSection: some View {
        Section {
            // 산 사람은 이 자리에서 내 회원 카드로, 무료면 요금제 화면으로 간다
            if let plan = purchases.tier.plan {
                LeeoMemberCardRow<CoolTimeSpec>(plan) { PaywallView() }
            } else {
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
            }
            if purchases.subscription != nil {
                Button(LeeoLadderText.manageSubscription) { showsManageSubscription = true }
                if purchases.product(ProEntitlement.graduateID) != nil {
                    Button(LeeoLadderText.switchToLifetimeEntry) { showsGraduation = true }
                }
            }
            LeeoTipJarLink<CoolTimeSpec>(tipJar: CoolTimeTip.tipJar)
            if let first = PurchaseManager.shared.store.gifts.first,
               let last = PurchaseManager.shared.store.gifts.last {
                GiftLink(first: first, last: last, gifts: PurchaseManager.shared.store.gifts)
            }
        } header: {
            Text(LeeoTipText.planSection)
        }
    }
}

// MARK: - Preview

#Preview {
    HomeView()
        .modelContainer(for: CooldownItem.self, inMemory: true)
}

// MARK: - 선물하기

/// 설정 ▸ 선물하기. 들어가면 칸 · 기간(Plus · Pro 1개월 · 1년)을 고르고 선물하는 한 화면이다(LeeoKit `LeeoGiftPickerView`).
/// ⚠️ 상품이 App Store 에서 와야 줄이 선다(`isAvailable`). 이미 보냈거나 결제만 되고 코드를 못 받은 선물이 있으면 늘 선다.
/// ⚠️ 선물 엔진은 따로 지켜본다 — 상품은 앱이 뜬 뒤에 온다. 적힌 순서대로 불러오므로 마지막이 오면 다 온 것이다.
/// ⚠️ 선물 화면 문구는 LeeoKit 카탈로그(`LeeoGiftText`)에 있다. 설정 줄 "선물하기" 만 앱 카탈로그에 있다.
private struct GiftLink: View {
    @ObservedObject var first: LeeoGiftStore
    @ObservedObject var last: LeeoGiftStore
    let gifts: [LeeoGiftStore]
    @State private var showSupport = false

    private var senders: [LeeoGiftStore] {
        gifts.filter { $0.isAvailable || $0.pendingCount > 0 || !$0.sentGifts.isEmpty }
    }

    var body: some View {
        let senders = self.senders
        if !senders.isEmpty {
            NavigationLink {
                LeeoGiftPickerView<CoolTimeSpec>(gifts: senders, showsRedeemLink: false,
                                                 onContactSupport: { showSupport = true })
                    .sheet(isPresented: $showSupport) {
                        NavigationStack {
                            LeeoFeedbackView<CoolTimeSpec>(initialType: .bug,
                                                           extraInfo: gifts.flatMap(\.supportLines),
                                                           initialCategory: .purchase)
                        }
                    }
            } label: {
                Label("선물하기", systemImage: "gift")
            }
        }
    }
}
