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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(mood.stone)
            field
                .onChange(of: text.wrappedValue) { _, value in
                    guard let limit, value.count > limit else { return }
                    text.wrappedValue = String(value.prefix(limit))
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
                .font(.system(size: 16))
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(minHeight: CGFloat(minLines) * 22 + 28, alignment: .top)
                .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(mood.softOutline, lineWidth: 1)
                }
        } else {
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(size: 16))
                .padding(.horizontal, 16)
                .frame(height: 56)
                .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(mood.softOutline, lineWidth: 1)
                }
        }
    }
}

struct LoverNoticeBanner: View {
    @Environment(\.mood) private var mood
    @Environment(NoticeCenter.self) private var notices

    var body: some View {
        VStack {
            if let notice = notices.current {
                Text(notice.text)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(notice.isError ? mood.error : mood.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(mood.softOutline.opacity(0.7), lineWidth: 1)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
        .animation(.easeOut(duration: 0.25), value: notices.current?.id)
        .allowsHitTesting(false)
    }
}
