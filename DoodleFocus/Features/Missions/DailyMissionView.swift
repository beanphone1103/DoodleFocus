import SwiftUI
import SwiftData

struct DailyMissionView: View {
    // Bool 不符合 Comparable，改用 createdAt 排序後在 View 層按 isClaimed 分組
    @Query(sort: \DailyMission.title) var missions: [DailyMission]
    @Environment(\.modelContext) private var modelContext

    // 未領取排前，已領取排後
    private var sortedMissions: [DailyMission] {
        missions.sorted { !$0.isClaimed && $1.isClaimed }
    }
    private var completedCount: Int { missions.filter(\.isCompleted).count }
    private var totalCount: Int { missions.count }

    var body: some View {
        NavigationStack {
            Group {
                if missions.isEmpty {
                    emptyState
                } else {
                    missionList
                }
            }
            .navigationTitle("每日任務")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Text("\(completedCount)/\(totalCount)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Mission List

    private var missionList: some View {
        List {
            // 進度總覽
            Section {
                OverallProgressRow(completed: completedCount, total: totalCount)
            }

            // 任務清單
            Section("任務") {
                ForEach(sortedMissions) { mission in
                    MissionRow(mission: mission) {
                        claimReward(for: mission)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 56))
                .foregroundStyle(DSColor.premiumGold)
            VStack(spacing: 6) {
                Text("今天先從一小段專注開始")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text("完成第一段專注後，DoodleFocus 會開始替你累積任務進度與獎勵。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("今天先從一小段專注開始，完成第一段專注後會開始累積任務進度與獎勵")
    }

    // MARK: - Actions

    private func claimReward(for mission: DailyMission) {
        guard mission.isCompleted, !mission.isClaimed else { return }
        mission.isClaimed = true
    }
}

// MARK: - OverallProgressRow

private struct OverallProgressRow: View {
    let completed: Int
    let total: Int

    private var ratio: Double {
        guard total > 0 else { return 0 }
        return Double(completed) / Double(total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("今日完成度")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(ratio * 100))%")
                    .font(.subheadline.bold())
                    .foregroundStyle(ratio >= 1 ? .green : .primary)
            }
            ProgressView(value: ratio)
                .tint(ratio >= 1 ? .green : .accentColor)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - MissionRow

private struct MissionRow: View {
    let mission: DailyMission
    let onClaim: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            // Icon
            Image(systemName: mission.iconName)
                .font(.title3)
                .foregroundStyle(mission.isCompleted ? .green : .accentColor)
                .frame(width: 32)

            // 內容
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(mission.title)
                        .font(.body)
                        .strikethrough(mission.isClaimed)
                        .foregroundStyle(mission.isClaimed ? .secondary : .primary)
                    Spacer()
                    // 領獎按鈕
                    if mission.isCompleted {
                        Button(action: onClaim) {
                            Label(mission.isClaimed ? "已領取" : "+\(mission.rewardAmount)",
                                  systemImage: mission.isClaimed ? "checkmark" : "gift.fill")
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    mission.isClaimed ? Color.secondary.opacity(0.15) : Color.green.opacity(0.15),
                                    in: Capsule()
                                )
                                .foregroundStyle(mission.isClaimed ? Color.secondary : Color.green)
                        }
                        .buttonStyle(.plain)
                        .disabled(mission.isClaimed)
                    } else {
                        Text("\(mission.currentValue)/\(mission.targetValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // 進度條（未完成才顯示）
                if !mission.isCompleted {
                    ProgressView(value: mission.progress)
                        .tint(.accentColor)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
