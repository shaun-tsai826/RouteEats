import SwiftUI

/// B＋C 混搭版的配色與共用元件樣式。
enum Theme {
    static let accent = Color(hex: 0x0F766E)
    static let accentSoft = Color(hex: 0xE6F4F2)
    static let accentInk = Color(hex: 0x115E59)
    static let background = Color(hex: 0xF4F6F8)
    static let card = Color.white
    static let border = Color(hex: 0xE3E8ED)
    static let fieldBorder = Color(hex: 0xD5DCE3)
    static let ink = Color(hex: 0x17202A)
    static let body = Color(hex: 0x3A4652)
    static let subtle = Color(hex: 0x5A6573)
    static let tabText = Color(hex: 0x4A5562)
    static let chipFill = Color(hex: 0xEEF2F5)
    static let good = Color(hex: 0x0F6B3E)
    static let warn = Color(hex: 0x8A4B00)
    static let avoid = Color(hex: 0x5B21B6)
    static let avoidMarker = Color(hex: 0x6D28D9)
    static let avoidSoft = Color(hex: 0xF3EEFB)
    static let noteFill = Color(hex: 0xF7F9FA)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

struct CardModifier: ViewModifier {
    var highlighted = false
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(highlighted ? Theme.accent : Theme.border, lineWidth: highlighted ? 2 : 1))
    }
}

extension View {
    func card(highlighted: Bool = false, padding: CGFloat = 16) -> some View {
        modifier(CardModifier(highlighted: highlighted, padding: padding))
    }
}

/// 主要按鈕：實心主色。
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 48
    var fill: Color = Theme.accent
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12).fill(fill.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)))
            .contentShape(Rectangle())
    }
}

/// 次要按鈕：白底細框。
struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 40
    var expand = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(Theme.body)
            .padding(.horizontal, 14)
            .frame(maxWidth: expand ? .infinity : nil, minHeight: height)
            .background(RoundedRectangle(cornerRadius: 10).fill(configuration.isPressed ? Theme.chipFill : .white))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.fieldBorder))
            .contentShape(Rectangle())
    }
}

/// 已選取狀態的柔和按鈕。
struct SoftButtonStyle: ButtonStyle {
    var height: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(Theme.accentInk)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accentSoft.opacity(configuration.isPressed ? 0.7 : 1)))
            .contentShape(Rectangle())
    }
}

/// 篩選用的膠囊按鈕。
struct ChipButtonStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(selected ? .white : Theme.body)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Capsule().fill(selected ? Theme.ink : .white))
            .overlay(Capsule().strokeBorder(selected ? .clear : Theme.fieldBorder))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 交通方式等「選一個」的大按鈕。
struct ChoiceButtonStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: selected ? .bold : .regular))
            .foregroundStyle(selected ? Theme.accentInk : Theme.body)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Theme.accentSoft : .white))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Theme.accent : Theme.fieldBorder, lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
    }
}

/// 帶編號標題的步驟卡片。
struct StepCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.accent)
            content
        }
        .card()
    }
}

struct Badge: View {
    let text: String
    var fg: Color = Theme.avoid
    var bg: Color = Theme.avoidSoft

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(fg)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(bg))
    }
}
