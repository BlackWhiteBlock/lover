import SwiftUI

/// 滚轮只修改草稿；确认才提交，取消及下拉关闭均使旧草稿失效。
struct DateSelectionDraft {
    var value = Date()
    private(set) var isActive = false

    mutating func begin(_ selection: Date, minDate: Date? = nil, maxDate: Date? = nil) {
        value = LoverDateSheet.clamped(selection, minDate: minDate, maxDate: maxDate)
        isActive = true
    }

    mutating func confirm(into selection: inout Date, minDate: Date? = nil, maxDate: Date? = nil) {
        guard isActive else { return }
        selection = LoverDateSheet.clamped(value, minDate: minDate, maxDate: maxDate)
        isActive = false
    }

    mutating func cancel() { isActive = false }
}

/// 对齐安卓 `LoverDateField` + `LoverDatePickerSheet`：只读字段 + 日历图标，
/// 点按从底部弹出滚轮弹层，点「确认」才写回；下拉关闭不改动原值。
struct LoverDateField: View {
    @Environment(\.mood) private var mood
    var label: String
    @Binding var selection: Date
    var minDate: Date? = nil
    var maxDate: Date? = nil
    /// 对齐安卓 supportingText：字段下方 labelSmall 辅助说明。
    var supportingText: String? = nil

    @State private var showSheet = false
    @State private var draft = DateSelectionDraft()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(mood.stone)
            Button {
                draft.begin(selection, minDate: minDate, maxDate: maxDate)
                showSheet = true
            } label: {
                HStack {
                    Text(Self.display(selection))
                        .font(.body)
                        .foregroundStyle(mood.ink)
                    Spacer()
                    Image(systemName: "calendar")
                        .font(.system(size: 15))
                        .foregroundStyle(mood.soft)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(mood.softOutline, lineWidth: 1)
                }
            }
            .buttonStyle(LoverPressStyle())
            if let supportingText {
                Text(supportingText)
                    .font(.system(size: 11))
                    .foregroundStyle(mood.stone)
                    .padding(.leading, 8)
                    .padding(.top, 4)
            }
        }
        .sheet(isPresented: $showSheet, onDismiss: { draft.cancel() }) {
            LoverDateSheet(title: label, selection: $draft.value, minDate: minDate, maxDate: maxDate) {
                draft.confirm(into: &selection, minDate: minDate, maxDate: maxDate)
                showSheet = false
            }
            .loverAdaptiveSheet()
            .presentationDragIndicator(.visible)
            .presentationBackground(mood.background)
        }
    }

    /// 与安卓 displayFormatter 同格式：yyyy年M月d日。
    static func display(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }
}

/// 对齐安卓 `LoverDatePickerSheet`：主题背景 + 标题 + 带星期的当前值预览 + 年月日滚轮 + 确认。
struct LoverDateSheet: View {
    @Environment(\.mood) private var mood
    @Environment(\.dismiss) private var dismiss
    var title: String
    @Binding var selection: Date
    var minDate: Date? = nil
    var maxDate: Date? = nil
    var onConfirm: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 22, weight: .medium, design: .serif))
                    .foregroundStyle(mood.accent)
                Text(Self.preview(selection))
                    .font(.system(size: 28, weight: .medium, design: .serif))
                    .foregroundStyle(mood.accent)
                    .padding(.bottom, 4)
                DatePicker("日期", selection: $selection, in: range, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Text("取消").frame(minWidth: 64, minHeight: 48).contentShape(Rectangle())
                    }
                    .foregroundStyle(mood.stone)
                    Button(action: onConfirm) {
                        Text("确认")
                            .font(.body)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(mood.soft, in: Capsule())
                    }
                }
                .buttonStyle(LoverPressStyle())
                .padding(.top, 8)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
            .padding(.top, 16)
            .loverSheetContentHeight()
        }
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .environment(\.calendar, .localGregorian)
    }

    /// 与安卓 dateWithWeekday 同格式：yyyy年M月d日 周X。
    static func preview(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 EEE"
        return formatter.string(from: date)
    }

    /// 默认范围对齐安卓：1970-01-01 ... 2100-12-31；边界按天归一，避免时分秒截掉边界日。
    private var range: ClosedRange<Date> {
        let calendar = Calendar.localGregorian
        let lower = minDate.map { calendar.startOfDay(for: $0) }
            ?? calendar.date(from: DateComponents(year: 1970, month: 1, day: 1))
            ?? .distantPast
        let upper = maxDate.map { calendar.date(bySettingHour: 23, minute: 59, second: 59, of: $0) ?? $0 }
            ?? calendar.date(from: DateComponents(year: 2100, month: 12, day: 31))
            ?? .distantFuture
        return lower...max(lower, upper)
    }

    static func clamped(_ date: Date, minDate: Date?, maxDate: Date?) -> Date {
        let calendar = Calendar.localGregorian
        var result = date
        if let minDate { result = max(result, calendar.startOfDay(for: minDate)) }
        if let maxDate {
            let upper = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: maxDate) ?? maxDate
            result = min(result, upper)
        }
        return result
    }
}