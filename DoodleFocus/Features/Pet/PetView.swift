import SwiftUI

struct PetView: View {
    @Environment(PetService.self) private var petService
    @Environment(FocusTimerService.self) private var timerService
    @Environment(TimeOfDayThemeService.self) private var themeService

    @State private var showStatus = false
    @State private var showNameEditor = false
    @State private var draftName = ""
    @State private var floatReward: String?
    @State private var rewardTask: Task<Void, Never>?

    private var pet: PetStatus { petService.pet }
    private var activePet: ShopItem? { petService.resolvedActivePet() }
    private var isWorking: Bool { timerService.isRunning && !timerService.isPaused }

    private var displayName: String {
        let trimmed = pet.customName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return activePet?.name ?? "專注夥伴"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    dividerScribble
                    petProfileCard
                    statRow
                }
                .padding(.horizontal, 22)
                .padding(.top, 22)
                .padding(.bottom, 34)
            }
            .background(PaperBackground(theme: themeService.theme).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showStatus) {
                PetStatusSheet(pet: pet, displayName: displayName)
                    .presentationDetents([.medium])
            }
            .alert("替夥伴取名", isPresented: $showNameEditor) {
                TextField("例如：豆豆", text: $draftName)
                    .accessibilityIdentifier("petNameTextField")
                Button("儲存") {
                    petService.updatePetName(draftName)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("最多 18 個字，留空會恢復預設名稱。")
            }
            .onChange(of: petService.pendingReward) { _, reward in
                guard let reward else { return }
                showFloatReward(coins: reward.coins)
                petService.clearPendingReward()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(DSColor.ribbonPink.opacity(0.25))
                    .frame(width: 46, height: 46)
                Image(systemName: "gift.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(DSColor.ribbonPink)
                    .rotationEffect(.degrees(-8))
            }

            Text("我的\(activePet?.name ?? "夥伴")")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(themeService.theme.ink.opacity(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            coinBadge
        }
    }

    private var coinBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DSColor.premiumGold)
            Text("\(pet.coins)")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .foregroundStyle(themeService.theme.ink.opacity(0.78))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(
            Capsule()
                .fill(DSColor.ribbonCream.opacity(0.32))
                .overlay(
                    Capsule()
                        .strokeBorder(themeService.theme.ink.opacity(0.42), lineWidth: 1.4)
                )
        )
        .accessibilityLabel("金幣 \(pet.coins)")
    }

    private var dividerScribble: some View {
        Capsule()
            .fill(themeService.theme.ink.opacity(0.40))
            .frame(width: 160, height: 2)
            .rotationEffect(.degrees(-1.2))
            .overlay {
                Capsule()
                    .stroke(DSColor.notebookPaper.opacity(0.38), lineWidth: 1)
                    .offset(x: -8, y: -1)
            }
    }

    private var petProfileCard: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .topTrailing) {
                petStage

                moodBadge
                    .padding(.top, 16)
                    .padding(.trailing, 16)

                if let floatReward {
                    Text(floatReward)
                        .font(.subheadline.bold())
                        .foregroundStyle(DSColor.warningOrange)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(DSColor.warningOrange.opacity(0.14), in: Capsule())
                        .offset(y: -22)
                        .transition(.asymmetric(
                            insertion: .offset(y: 0).combined(with: .opacity),
                            removal: .offset(y: -20).combined(with: .opacity)
                        ))
                }
            }

            VStack(spacing: 5) {
                Button {
                    draftName = displayName
                    showNameEditor = true
                } label: {
                    HStack(spacing: 8) {
                        Text(displayName)
                            .font(.system(size: 31, weight: .bold, design: .rounded))
                            .foregroundStyle(DSColor.inkDay.opacity(0.80))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Image(systemName: "pencil")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(DSColor.inkDay.opacity(0.68))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("petNameEditButton")
                .accessibilityLabel("編輯夥伴名稱，目前名稱 \(displayName)")

                Text(levelText)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.48))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.bottom, 4)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(DSColor.notebookPaper.opacity(0.72))
        )
        .overlay {
            JitterRoundedRectangle(cornerRadius: 22, amplitude: 1.2, seed: 221)
                .stroke(DSColor.inkDay.opacity(0.58), lineWidth: 1.4)
                .padding(2)
                .allowsHitTesting(false)
        }
        .accessibilityIdentifier("petProfileCard")
    }

    private var petStage: some View {
        Button {
            withAnimation(.spring(duration: 0.28)) {
                petService.cycleMoodPreview()
            }
            HapticService.shared.tap()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                DSColor.ribbonCream.opacity(0.88),
                                moodColor.opacity(0.18),
                                DSColor.notebookPaper.opacity(0.74)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 300)

                PetAnimationView(
                    item: activePet,
                    mood: pet.moodState,
                    isWorking: isWorking,
                    workActivity: timerService.currentActivity,
                    equippedItemIDs: pet.equippedItemIDs
                )
                .frame(width: 230, height: 230)
                .accessibilityIdentifier("petAvatar")
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("petAvatar")
        .accessibilityLabel("\(displayName)，\(pet.moodState.description)")
        .accessibilityHint("點兩下切換心情狀態")
    }

    private var moodBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: pet.moodState.systemImage)
                .font(.system(size: 13, weight: .semibold))
            Text(isWorking ? "專注中" : pet.moodState.description)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(DSColor.inkDay.opacity(0.70))
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(DSColor.notebookPaper.opacity(0.78), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(DSColor.inkDay.opacity(0.35), lineWidth: 1.1)
        )
        .accessibilityIdentifier("petMoodBadge")
    }

    private var statRow: some View {
        HStack(spacing: 14) {
            statCard(title: "親密度", value: intimacyHearts, valueIsSymbolic: true)
            statCard(title: "累積專注", value: "\(max(0, pet.totalFocusMinutes / 60)) h")
            statCard(title: "連續打卡", value: "\(pet.streakDays) 天")
        }
    }

    private func statCard(title: String, value: String, valueIsSymbolic: Bool = false) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.70))
            Text(value)
                .font(.system(size: valueIsSymbolic ? 18 : 22, weight: .bold, design: .rounded))
                .foregroundStyle(valueIsSymbolic ? DSColor.ribbonPink : DSColor.inkDay.opacity(0.78))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 86)
        .background(DSColor.notebookPaper.opacity(0.68), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            JitterRoundedRectangle(cornerRadius: 15, amplitude: 0.9, seed: UInt64(abs(title.hashValue)))
                .stroke(DSColor.inkDay.opacity(0.48), lineWidth: 1.2)
                .padding(1)
                .allowsHitTesting(false)
        }
    }

    private var levelText: String {
        let level = max(1, pet.totalFocusMinutes / 120 + 1)
        return "Lv. \(level) - \(activePet?.itemDescription ?? "一起慢慢累積專注")"
    }

    private var intimacyHearts: String {
        let filled = min(5, max(1, pet.mood / 20))
        return String(repeating: "♥", count: filled) + String(repeating: "♡", count: 5 - filled)
    }

    private var moodColor: Color {
        switch pet.moodState {
        case .happy:        DSColor.moodHappy
        case .normal:       DSColor.ribbonMint
        case .sad:          DSColor.ribbonBlue
        case .disappointed: DSColor.inkSecondaryDay
        }
    }

    private func showFloatReward(coins: Int) {
        guard coins > 0 else { return }
        floatReward = "金幣 +\(coins)"
        rewardTask?.cancel()
        rewardTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { floatReward = nil }
        }
    }
}

// MARK: - Status Sheet

private struct PetStatusSheet: View {
    let pet: PetStatus
    let displayName: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(displayName) {
                    statusRow("心情", value: "\(pet.moodState.description) \(pet.mood) / 100", icon: pet.moodState.systemImage)
                    ProgressView(value: Double(pet.mood) / 100.0)
                        .tint(moodColor(for: pet.moodState))
                    statusRow("金幣", value: "\(pet.coins)", icon: "cup.and.saucer.fill")
                    statusRow("連續打卡", value: "\(pet.streakDays) 天", icon: "calendar.badge.checkmark")
                }

                Section("如何提升") {
                    Label("完成一次專注：金幣 +2/分、心情 +10", systemImage: "timer")
                    Label("完成待辦事項：金幣 +15、心情 +10", systemImage: "checkmark.circle")
                }
            }
            .navigationTitle("夥伴狀態")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("關閉") { dismiss() }
                }
            }
        }
    }

    private func statusRow(_ title: String, value: String, icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }

    private func moodColor(for state: PetStatus.MoodState) -> Color {
        switch state {
        case .happy:        DSColor.moodHappy
        case .normal:       DSColor.ribbonMint
        case .sad:          DSColor.ribbonBlue
        case .disappointed: DSColor.inkSecondaryDay
        }
    }
}
