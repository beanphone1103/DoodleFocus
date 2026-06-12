import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(TimeOfDayThemeService.self) private var themeService
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var onComplete: () -> Void

    @State private var page = 0
    @State private var taskDrafts = [
        "完成一段 25 分鐘專注",
        "整理今天最重要的一件事",
        "睡前回來看看夥伴"
    ]

    private let pages: [OnboardingPage] = [
        .init(
            icon: "pawprint.fill",
            title: "照顧你的專注夥伴",
            message: "每次專注都會讓夥伴更有精神，完成待辦還能額外提升心情。"
        ),
        .init(
            icon: "cup.and.saucer.fill",
            title: "專注會變成金幣",
            message: "金幣可以在小提籃換新夥伴；先完成短短 5 分鐘也算開始。"
        ),
        .init(
            icon: "calendar.badge.checkmark",
            title: "每天回來保住連續紀錄",
            message: "今天完成一次專注就會延續 streak；忘記時，夥伴會溫柔提醒你。"
        )
    ]

    var body: some View {
        ZStack {
            PaperBackground(theme: themeService.theme, cornerShadow: true)

            VStack(spacing: 24) {
                Spacer(minLength: 24)

                pageCard

                HStack(spacing: 8) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? themeService.theme.ink : themeService.theme.inkSecondary.opacity(0.35))
                            .frame(width: index == page ? 24 : 8, height: 8)
                    }
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.28), value: page)

                Button {
                    if page == pages.count - 1 {
                        createStarterTasks()
                        onComplete()
                    } else {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.32)) {
                            page += 1
                        }
                    }
                } label: {
                    Label(page == pages.count - 1 ? "建立並開始" : "下一步", systemImage: page == pages.count - 1 ? "checkmark.circle.fill" : "arrow.right")
                        .font(DSFont.title(17))
                        .foregroundStyle(DSColor.inkDay)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(DSColor.ribbonMint, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 28)
                .accessibilityIdentifier(page == pages.count - 1 ? "onboardingStartButton" : "onboardingNextButton")

                Button("略過") {
                    onComplete()
                }
                .font(DSFont.caption(13))
                .foregroundStyle(themeService.theme.inkSecondary)
                .padding(.bottom, 24)
            }
        }
    }

    private var pageCard: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(DSColor.ribbonCream.opacity(themeService.currentPhase == .night ? 0.42 : 0.70))
                    .frame(width: 154, height: 154)
                Circle()
                    .stroke(themeService.theme.ink.opacity(0.22), lineWidth: 1.5)
                    .frame(width: 132, height: 132)
                    .rotationEffect(.degrees(-4))
                Image(systemName: pages[page].icon)
                    .font(.system(size: 62, weight: .semibold))
                    .foregroundStyle(DSColor.ribbonBlue)
                    .rotationEffect(.degrees(page == 1 ? -5 : 4))
            }

            if page == pages.count - 1 {
                starterTaskEditor
            } else {
                VStack(spacing: 10) {
                    Text(pages[page].title)
                        .font(DSFont.display(30))
                        .foregroundStyle(themeService.theme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.82)

                    Text(pages[page].message)
                        .font(DSFont.body(17))
                        .foregroundStyle(themeService.theme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)
                }
            }
        }
        .padding(.horizontal, 28)
        .id(page)
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }

    private var starterTaskEditor: some View {
        VStack(spacing: 12) {
            VStack(spacing: 8) {
                Text("先寫下今天的 3 件事")
                    .font(DSFont.display(28))
                    .foregroundStyle(themeService.theme.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)

                Text("等等回到首頁，夥伴會把它們放在「今天要完成」裡提醒你。")
                    .font(DSFont.body(16))
                    .foregroundStyle(themeService.theme.inkSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                ForEach(taskDrafts.indices, id: \.self) { index in
                    HStack(spacing: 10) {
                        Text("\(index + 1)")
                            .font(DSFont.caption(12))
                            .foregroundStyle(DSColor.inkDay)
                            .frame(width: 24, height: 24)
                            .background(DSColor.ribbonCream, in: Circle())

                        TextField("今天要完成的事", text: $taskDrafts[index])
                            .font(DSFont.body(15))
                            .foregroundStyle(themeService.theme.ink)
                            .textInputAutocapitalization(.never)
                            .submitLabel(index == taskDrafts.indices.last ? .done : .next)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(DSColor.notebookPaper.opacity(themeService.currentPhase == .night ? 0.88 : 0.72))
                    )
                    .overlay {
                        JitterRoundedRectangle(cornerRadius: 14, amplitude: 0.8, seed: UInt64(510 + index))
                            .stroke(themeService.theme.ink.opacity(0.22), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }
            }
            .accessibilityIdentifier("onboardingStarterTasks")
        }
    }

    private func createStarterTasks() {
        let today = Calendar.current.startOfDay(for: Date())
        for draft in taskDrafts {
            let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            modelContext.insert(TodoTask(title: title, priority: 1, dueDate: today))
        }
        try? modelContext.save()
    }
}

private struct OnboardingPage {
    let icon: String
    let title: String
    let message: String
}

#Preview("Onboarding") {
    OnboardingView {}
        .environment(TimeOfDayThemeService())
}
