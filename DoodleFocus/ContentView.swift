import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(FocusTimerService.self) private var timerService
    @State private var selectedTab: Int = 1
    @State private var showLockToast: Bool = false
    @State private var toastTask: Task<Void, Never>?
    @State private var showDistractionOverlay: Bool = false

    private var isFocusLocked: Bool { timerService.isRunning }

    private var lockedTabBinding: Binding<Int> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                guard newTab != 1, isFocusLocked else {
                    selectedTab = newTab
                    return
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                triggerLockToast()
            }
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: lockedTabBinding) {
                TaskListView()
                    .tabItem { Label("待辦", systemImage: "checklist") }
                    .tag(0)

                FocusTimerView()
                    .tabItem { Label("專注", systemImage: "timer") }
                    .tag(1)

                DailyMissionView()
                    .tabItem { Label("每日", systemImage: "star.circle") }
                    .tag(2)

                PetView()
                    .tabItem { Label("夥伴", systemImage: "pawprint") }
                    .tag(3)
            }

            if showLockToast {
                lockToastBanner
                    .padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: showLockToast)
        .onChange(of: timerService.isRunning) { _, isRunning in
            if isRunning { selectedTab = 1 }
        }
        .onChange(of: timerService.distractionCount) { _, count in
            if count > 0 {
                withAnimation(.spring(duration: 0.4)) {
                    showDistractionOverlay = true
                }
            }
        }
        .overlay {
            if showDistractionOverlay {
                distractionOverlay
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showDistractionOverlay)
    }

    // MARK: - Lock Toast

    private var lockToastBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
            Text("專注中，請先完成或停止計時")
                .font(.footnote)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.orange, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
    }

    private func triggerLockToast() {
        showLockToast = true
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2), clock: .continuous)
            guard !Task.isCancelled else { return }
            await MainActor.run { showLockToast = false }
        }
    }

    // MARK: - Distraction Full-Screen Overlay

    private var distractionOverlay: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()

            VStack(spacing: 28) {
                // 寵物表情
                Text("😰")
                    .font(.system(size: 72))

                // 離開時間
                VStack(spacing: 6) {
                    Text("你剛才離開了")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(timerService.lastDistractionSeconds) 秒")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                }

                // 懲罰提示
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                    Text("寵物心情 -5")
                        .fontWeight(.medium)
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.red.opacity(0.12), in: Capsule())

                // 按鈕
                VStack(spacing: 12) {
                    Button {
                        withAnimation { showDistractionOverlay = false }
                    } label: {
                        Text("繼續專注")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16))
                    }

                    Button(role: .destructive) {
                        withAnimation { showDistractionOverlay = false }
                        timerService.stop()
                    } label: {
                        Text("放棄此次專注")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(32)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
            .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
            .padding(.horizontal, 28)
        }
    }
}
