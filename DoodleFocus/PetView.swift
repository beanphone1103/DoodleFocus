import SwiftUI

struct PetView: View {
    @Environment(PetService.self) private var petService
    @Environment(FocusTimerService.self) private var timerService
    @State private var showStatus = false
    @State private var floatReward: String? = nil
    @State private var rewardTask: Task<Void, Never>? = nil

    private var pet: PetStatus { petService.pet }
    private var isWorking: Bool { timerService.isRunning && !timerService.isPaused }

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Spacer()

                ZStack(alignment: .top) {
                    Button {
                        showStatus = true
                    } label: {
                        petAvatar
                    }
                    .buttonStyle(.plain)

                    if let reward = floatReward {
                        Text(reward)
                            .font(.subheadline.bold())
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.orange.opacity(0.15), in: Capsule())
                            .offset(y: -32)
                            .transition(.asymmetric(
                                insertion: .offset(y: 0).combined(with: .opacity),
                                removal: .offset(y: -20).combined(with: .opacity)
                            ))
                    }
                }
                .animation(.easeOut(duration: 0.4), value: floatReward)

                if isWorking {
                    workingLabel
                } else {
                    Text(pet.moodState.description)
                        .font(.title2.bold())
                        .foregroundStyle(moodColor)
                }

                HStack(spacing: 16) {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(.purple)
                        Text("EXP \(pet.exp)")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 4) {
                        Image(systemName: "dollarsign.circle")
                            .foregroundStyle(.yellow)
                        Text("\(pet.coins) 金幣")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()
            }
            .navigationTitle("我的夥伴")
            .animation(.easeInOut, value: isWorking)
            .animation(.easeInOut, value: pet.mood)
            .sheet(isPresented: $showStatus) {
                PetStatusSheet(pet: pet)
                    .presentationDetents([.medium])
            }
            .onChange(of: petService.pendingReward) { _, reward in
                guard let reward else { return }
                showFloatReward(exp: reward.exp, coins: reward.coins)
                petService.clearPendingReward()
            }
        }
    }

    private func showFloatReward(exp: Int, coins: Int) {
        var parts: [String] = []
        if exp > 0 { parts.append("EXP +\(exp)") }
        if coins > 0 { parts.append("金幣 +\(coins)") }
        guard !parts.isEmpty else { return }
        floatReward = parts.joined(separator: "  ")
        rewardTask?.cancel()
        rewardTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { floatReward = nil }
        }
    }

    // MARK: - 寵物圖示

    private var petAvatar: some View {
        ZStack {
            Circle()
                .fill((isWorking ? Color.orange : moodColor).opacity(0.15))
                .frame(width: 180, height: 180)

            Image(systemName: isWorking ? "figure.run" : pet.moodState.systemImage)
                .font(.system(size: 80))
                .foregroundStyle(isWorking ? Color.orange : moodColor)
                .symbolEffect(.bounce.byLayer, options: .repeating, value: isWorking)
        }
    }

    private var workingLabel: some View {
        VStack(spacing: 6) {
            Text(pet.moodState.workingLabel)
                .font(.title3.bold())
                .foregroundStyle(.orange)
            Text("完成後獲得 EXP 與金幣")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var moodColor: Color {
        switch pet.moodState {
        case .happy:        .yellow
        case .normal:       .green
        case .sad:          .blue
        case .disappointed: .gray
        }
    }
}

// MARK: - 狀態詳情 Sheet

private struct PetStatusSheet: View {
    let pet: PetStatus
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("資源") {
                    HStack {
                        Label("EXP \(pet.exp)", systemImage: "sparkles")
                            .font(.title3.bold())
                            .foregroundStyle(.purple)
                        Spacer()
                        Text("專注每分鐘 +10")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Label("\(pet.coins) 金幣", systemImage: "dollarsign.circle")
                            .font(.title3.bold())
                            .foregroundStyle(.yellow)
                        Spacer()
                        Text("專注每分鐘 +2")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("心情") {
                    HStack {
                        Label(pet.moodState.description, systemImage: pet.moodState.systemImage)
                            .font(.title3.bold())
                        Spacer()
                        Text("\(pet.mood) / 100")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(pet.mood) / 100.0)
                        .tint(moodColor(for: pet.moodState))
                }

                Section("如何提升") {
                    Label("完成一次專注：EXP +10/分、金幣 +2/分、心情 +10", systemImage: "timer")
                    Label("完成待辦事項：EXP +5、金幣 +15、心情 +10", systemImage: "checkmark.circle")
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

    private func moodColor(for state: PetStatus.MoodState) -> Color {
        switch state {
        case .happy:        .yellow
        case .normal:       .green
        case .sad:          .blue
        case .disappointed: .gray
        }
    }
}
