//
//  TaskTagSettingsView.swift
//  DoodleFocus
//
//  R3 — TaskTag 設定頁（建立 / 編輯 / 刪除）
//
//  規格（Q6 決議）：
//  - isBuiltIn = true 的四個預設 tag 不可刪除（無滑動刪除）
//  - custom tag 建立時系統隨機指派 PetActivity；
//    編輯時允許手動修改名稱、顏色、icon，不允許修改 petActivityHint（避免混亂）
//  - 刪除 custom tag 後，相關 TodoTask.tagID 仍保留值（orphan），UI 顯示時視為 generic
//

import SwiftUI
import SwiftData

struct TaskTagSettingsView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \TaskTag.sortOrder)
    private var tags: [TaskTag]

    @State private var showAddSheet    = false
    @State private var editingTag: TaskTag? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.paperDay.ignoresSafeArea()

                List {
                    Section {
                        ForEach(tags.filter { $0.isBuiltIn }) { tag in
                            tagRow(tag, editable: false)
                        }
                    } header: {
                        sectionHeader("預設標籤（不可刪除）")
                    }

                    Section {
                        ForEach(tags.filter { !$0.isBuiltIn }) { tag in
                            tagRow(tag, editable: true)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        deleteTag(tag)
                                    } label: {
                                        Label("刪除", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                    Button {
                                        editingTag = tag
                                    } label: {
                                        Label("編輯", systemImage: "pencil")
                                    }
                                    .tint(DSColor.ribbonBlue)
                                }
                        }

                        Button {
                            showAddSheet = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(DSColor.ribbonMint)
                                Text("新增標籤")
                                    .foregroundStyle(DSColor.inkDay)
                            }
                            .font(.system(size: 15))
                        }
                    } header: {
                        sectionHeader("自訂標籤")
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("管理標籤")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(DSColor.inkDay)
                }
            }
            .sheet(isPresented: $showAddSheet) {
                TagEditSheet(tag: nil) { name, colorHex, icon in
                    createTag(name: name, colorHex: colorHex, icon: icon)
                }
            }
            .sheet(item: $editingTag) { tag in
                TagEditSheet(tag: tag) { name, colorHex, icon in
                    updateTag(tag, name: name, colorHex: colorHex, icon: icon)
                }
            }
        }
    }

    // MARK: - Tag Row

    private func tagRow(_ tag: TaskTag, editable: Bool) -> some View {
        HStack(spacing: 12) {
            // 顏色圓點 + icon
            ZStack {
                Circle()
                    .fill(Color(hex: tag.colorHex).opacity(0.20))
                    .frame(width: 36, height: 36)
                Image(systemName: tag.iconSystemName)
                    .font(.system(size: 15))
                    .foregroundStyle(Color(hex: tag.colorHex))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(tag.name)
                    .font(.system(size: 15))
                    .foregroundStyle(DSColor.inkDay)
                Text(tag.petActivityHint.displayName)
                    .font(.system(size: 11))
                    .foregroundStyle(DSColor.inkSecondaryDay)
            }

            Spacer()

            if tag.isBuiltIn {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.4))
            } else if editable {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.4))
                    .onTapGesture { editingTag = tag }
            }
        }
        .padding(.vertical, 4)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(DSColor.inkSecondaryDay)
            .textCase(nil)
    }

    // MARK: - CRUD

    private func createTag(name: String, colorHex: String, icon: String) {
        let maxOrder = tags.filter { !$0.isBuiltIn }.map(\.sortOrder).max() ?? 3
        let newTag = TaskTag(
            name: name,
            colorHex: colorHex,
            iconSystemName: icon,
            petActivityHint: TaskTag.randomActivityForCustomTag(),
            isBuiltIn: false,
            sortOrder: maxOrder + 1
        )
        modelContext.insert(newTag)
        try? modelContext.save()
        HapticService.shared.success()
    }

    private func updateTag(_ tag: TaskTag, name: String, colorHex: String, icon: String) {
        tag.name = name
        tag.colorHex = colorHex
        tag.iconSystemName = icon
        try? modelContext.save()
        HapticService.shared.tap()
    }

    private func deleteTag(_ tag: TaskTag) {
        guard !tag.isBuiltIn else { return }
        modelContext.delete(tag)
        try? modelContext.save()
        HapticService.shared.impact()
    }
}

// MARK: - Tag Edit Sheet

private struct TagEditSheet: View {

    let tag: TaskTag?               // nil = 新增模式
    let onSave: (String, String, String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var colorHex: String
    @State private var iconName: String

    // 可選 icon 池（SF Symbols）
    private let iconPool = [
        "book.fill", "briefcase.fill", "figure.run", "house.fill",
        "music.note", "paintbrush.fill", "fork.knife", "camera.fill",
        "dumbbell.fill", "brain.head.profile", "pencil", "laptopcomputer",
        "gamecontroller.fill", "cart.fill", "airplane", "heart.fill"
    ]

    // 可選顏色池（hex）
    private let colorPool = [
        "#99BDE0", "#9ED6C7", "#E89E9E", "#F0DC99",
        "#B8A9D9", "#F4A460", "#90EE90", "#FFB6C1",
        "#87CEEB", "#DDA0DD", "#98FB98", "#F08080"
    ]

    init(tag: TaskTag?, onSave: @escaping (String, String, String) -> Void) {
        self.tag = tag
        self.onSave = onSave
        _name      = State(initialValue: tag?.name          ?? "")
        _colorHex  = State(initialValue: tag?.colorHex      ?? "#99BDE0")
        _iconName  = State(initialValue: tag?.iconSystemName ?? "tag.fill")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.paperDay.ignoresSafeArea()

                Form {
                    // 預覽
                    Section {
                        HStack {
                            Spacer()
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle()
                                        .fill(Color(hex: colorHex).opacity(0.20))
                                        .frame(width: 56, height: 56)
                                    Image(systemName: iconName)
                                        .font(.system(size: 24))
                                        .foregroundStyle(Color(hex: colorHex))
                                }
                                Text(name.isEmpty ? "標籤名稱" : name)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(name.isEmpty ? DSColor.inkSecondaryDay : DSColor.inkDay)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 8)
                        .listRowBackground(DSColor.notebookPaper)
                    }

                    // 名稱
                    Section("名稱") {
                        TextField("例如：讀書", text: $name)
                            .listRowBackground(DSColor.notebookPaper)
                    }

                    // 顏色
                    Section("顏色") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                            ForEach(colorPool, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Circle().strokeBorder(
                                            colorHex == hex ? DSColor.inkDay : .clear,
                                            lineWidth: 2.5
                                        )
                                    )
                                    .onTapGesture { colorHex = hex }
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(DSColor.notebookPaper)
                    }

                    // Icon
                    Section("圖示") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
                            ForEach(iconPool, id: \.self) { icon in
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(iconName == icon ? Color(hex: colorHex).opacity(0.20) : DSColor.paperDay)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .strokeBorder(
                                                    iconName == icon ? Color(hex: colorHex) : DSColor.inkDay.opacity(0.10),
                                                    lineWidth: iconName == icon ? 1.5 : 1
                                                )
                                        )
                                    Image(systemName: icon)
                                        .font(.system(size: 20))
                                        .foregroundStyle(iconName == icon ? Color(hex: colorHex) : DSColor.inkSecondaryDay)
                                }
                                .frame(height: 42)
                                .onTapGesture { iconName = icon }
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(DSColor.notebookPaper)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(tag == nil ? "新增標籤" : "編輯標籤")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(DSColor.inkSecondaryDay)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("儲存") {
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        onSave(name.trimmingCharacters(in: .whitespaces), colorHex, iconName)
                        dismiss()
                    }
                    .foregroundStyle(name.isEmpty ? DSColor.inkSecondaryDay : DSColor.inkDay)
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - PetActivity displayName

private extension PetActivity {
    var displayName: String {
        switch self {
        case .study:    return "學習情境"
        case .work:     return "工作情境"
        case .exercise: return "運動情境"
        case .life:     return "生活情境"
        case .generic:  return "通用情境"
        }
    }
}

// MARK: - Color from hex helper

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        Scanner(string: h).scanHexInt64(&rgb)
        let r = Double((rgb >> 16) & 0xFF) / 255
        let g = Double((rgb >>  8) & 0xFF) / 255
        let b = Double( rgb        & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
