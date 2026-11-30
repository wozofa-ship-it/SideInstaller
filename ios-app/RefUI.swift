import SwiftUI

/// 参考图（轻松签风格）的视觉语言：亮蓝顶栏 + 浅灰底 + 白圆角卡 +
/// 左名右态行 + 蓝色胶囊按钮。2026-12-01 起，五页陆续切到这套；
/// 行为一字不动，只换呈现。
enum RefColors {
    /// 顶栏蓝 #29B6F6：参考图每页顶上的亮蓝条。
    static let skyBlue = Color(red: 41 / 255, green: 182 / 255, blue: 246 / 255)
    /// 页面底灰 #F5F5F7：参考图的页面背景（与
    /// systemGroupedBackground 同色系，卡片白底时能分出层次）。
    static let pageGray = Color(red: 245 / 255, green: 245 / 255, blue: 247 / 255)
}

/// 蓝色胶囊按钮：参考图源页的“下载”按钮同款——蓝底白字。
/// 蓝固定用参考蓝，不跟主题 accent 走（主题色是用户自选的，
/// 参考蓝是这套视觉语言的一部分）。
struct RefPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(RefColors.skyBlue))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
