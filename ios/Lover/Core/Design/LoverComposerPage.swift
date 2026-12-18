import SwiftUI

/// 对齐安卓 `ComposerScaffold`：渐变顶栏（返回箭头 + 标题/副标题 + 可选右上文字按钮）、
/// 渐变滚动内容区（间距 18 / 水平 20 / 底部 24）、底部固定主按钮（52h / 圆角 22）。
struct LoverComposerPage<Content: View>: View {
    @Environment(\.mood) private var mood
    var title: String
    var subtitle: String
    var actionEnabled: Bool
    var actionLabel: String
    var showTopAction: Bool = true
    var secondaryLabel: String? = nil
    var onSecondary: (() -> Void)? = nil
    var secondaryEnabled: Bool = true
    var onClose: () -> Void
    var onAction: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    content()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                LinearGradient(
                    colors: [mood.background, mood.softSurface.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            bottomBar
        }
        .loverReadableWidth()
        .background(mood.background.ignoresSafeArea())
        .overlay { LoverNoticeBanner() }
    }

    /// 顶栏：blush 0.85 → background 垂直渐变，返回箭头 48pt 点击区，标题 titleLarge / 副标题 labelSmall。
    private var topBar: some View {
        HStack(spacing: 0) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(mood.accent)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LoverPressStyle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 22, design: .serif))
                    .foregroundStyle(mood.accent)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(mood.stone)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            if showTopAction {
                Button(action: onAction) {
                    Text(actionLabel)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(actionEnabled ? mood.soft : mood.stone.opacity(0.4))
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(LoverPressStyle())
                .disabled(!actionEnabled)
            } else {
                Spacer().frame(width: 48)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            LinearGradient(
                colors: [mood.blush.opacity(0.85), mood.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    /// 底栏：background 0.96，主按钮 52h / 圆角 22，禁用时 softOutline 底。
    private var bottomBar: some View {
        VStack(spacing: 4) {
            Button(action: onAction) {
                Text(actionLabel)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(actionEnabled ? Color.white : mood.ink.opacity(0.38))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(
                        actionEnabled ? mood.soft : mood.softOutline,
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                    )
            }
            .buttonStyle(LoverPressStyle())
            .disabled(!actionEnabled)
            if let secondaryLabel, let onSecondary {
                Button(action: onSecondary) {
                    Text(secondaryLabel)
                        .font(.system(size: 15))
                        .foregroundStyle(mood.stone)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
                .buttonStyle(LoverPressStyle())
                .disabled(!secondaryEnabled)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(mood.background.opacity(0.96).ignoresSafeArea(edges: .bottom))
    }
}

/// 对齐安卓 `SoftEditorChip`：圆角 18，选中 blush 底 / soft 字 / soft 0.35 描边，未选白底 / stone 字。
struct LoverEditorChip: View {
    @Environment(\.mood) private var mood
    var label: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(selected ? mood.soft : mood.stone)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? mood.blush : Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(selected ? mood.soft.opacity(0.35) : mood.softOutline)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .buttonStyle(LoverPressStyle())
    }
}

/// 对齐安卓删除用 `OutlinedButton`：圆角 22 描边按钮，可选 trash 图标，默认 0xC45C5C。
struct LoverDangerOutlineButton: View {
    var label: String
    var systemImage: String? = "trash"
    var tint: Color = Color(hex: 0xC45C5C)
    var borderOpacity: Double = 0.5
    /// 默认描边随 tint；安卓 MediaEdit 删除按钮用主题 outline 描边，可单独指定。
    var borderTint: Color? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 18))
                }
                Text(label)
                    .font(.system(size: 15, weight: .medium))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke((borderTint ?? tint).opacity(borderOpacity), lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(LoverPressStyle())
    }
}