import SwiftUI
import UIKit

struct SoftField: View {
    @Environment(\.mood) private var mood
    var label: String
    var text: Binding<String>
    var placeholder: String = ""
    var keyboard: UIKeyboardType = .default
    var limit: Int?
    /// 对齐安卓 SoftTextField minLines：>1 时多行输入，最小高度随行数增长。
    var minLines: Int = 1
    var supportingText: String? = nil
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(focused ? mood.accent : mood.stone)
            field
                .focused($focused)
                .onChange(of: text.wrappedValue) { _, value in
                    guard let limit, value.count > limit else { return }
                    text.wrappedValue = String(value.prefix(limit))
                }
            if let supportingText {
                Text(supportingText).font(.caption).foregroundStyle(mood.stone).padding(.leading, 8)
            }
        }
    }

    @ViewBuilder
    private var field: some View {
        if minLines > 1 {
            TextField(placeholder, text: text, axis: .vertical)
                .lineLimit(minLines...)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(minHeight: CGFloat(minLines) * 22 + 28, alignment: .top)
                .background(focused ? Color.white.opacity(0.96) : mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(focused ? mood.soft.opacity(0.55) : mood.softOutline, lineWidth: focused ? 1.5 : 1)
                }
        } else {
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body)
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .background(focused ? Color.white.opacity(0.96) : mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(focused ? mood.soft.opacity(0.55) : mood.softOutline, lineWidth: focused ? 1.5 : 1)
                }
        }
    }
}

struct LoverNoticeBanner: View {
    @Environment(\.mood) private var mood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(NoticeCenter.self) private var notices

    var body: some View {
        VStack {
            if let notice = notices.current {
                let accent = notice.isError ? mood.error : notice.kind == .success ? mood.accent : mood.stone
                let wash = notice.isError ? Color(hex: 0xFFF0F0) : notice.kind == .success ? mood.blush : mood.softSurface
                HStack(spacing: 12) {
                    Image(systemName: notice.kind.symbol)
                        .font(.system(size: 22))
                        .foregroundStyle(accent)
                        .padding(8)
                        .background(accent.opacity(0.12), in: Circle())
                    Text(notice.text)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(notice.kind == .success ? mood.accent : mood.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(LinearGradient(colors: [.white.opacity(0.98), wash.opacity(0.92)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(mood.softOutline.opacity(0.7)))
                .shadow(color: accent.opacity(0.14), radius: 10, y: 4)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(maxWidth: 600)
                .accessibilityElement(children: .combine)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: notices.current?.id)
        .allowsHitTesting(false)
    }
}
