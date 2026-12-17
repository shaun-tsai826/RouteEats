import AppKit
import SwiftUI

/// B＋C 混搭版的配色與共用元件樣式。每個顏色都有白天與夜間兩種值，跟著視窗外觀自動切換。
enum Theme {
    static let accent = Color.dynamic(0x0F766E, 0x3CC5B6)        // 文字、線條、圖示
    static let accentFill = Color.dynamic(0x0F766E, 0x0F766E)    // 實心按鈕底色（上面放白字）
    static let accentSoft = Color.dynamic(0xE6F4F2, 0x153B38)
    static let accentInk = Color.dynamic(0x115E59, 0x8EE3D8)
    static let background = Color.dynamic(0xF4F6F8, 0x0F1418)
    static let card = Color.dynamic(0xFFFFFF, 0x182026)
    static let border = Color.dynamic(0xE3E8ED, 0x2A343D)
    static let fieldBorder = Color.dynamic(0xD5DCE3, 0x3A4651)
    static let ink = Color.dynamic(0x17202A, 0xE8EDF2)
    /// 放在 ink 底色上的文字。
    static let inverse = Color.dynamic(0xFFFFFF, 0x0F1418)
    static let body = Color.dynamic(0x3A4652, 0xC3CCD5)
    static let subtle = Color.dynamic(0x5A6573, 0x95A2AF)
    static let tabText = Color.dynamic(0x4A5562, 0xA9B4BF)
    static let chipFill = Color.dynamic(0xEEF2F5, 0x232D35)
    static let good = Color.dynamic(0x0F6B3E, 0x5BD48A)
    static let warn = Color.dynamic(0x8A4B00, 0xF0A64A)
    static let warnFill = Color.dynamic(0xB45309, 0xB45309)
    static let warnSoft = Color.dynamic(0xFDF3E3, 0x33270F)
    static let danger = Color.dynamic(0xB42318, 0xFF8A80)
    static let avoid = Color.dynamic(0x5B21B6, 0xC4B5FD)
    static let avoidMarker = Color.dynamic(0x6D28D9, 0x8B5CF6)
    static let avoidSoft = Color.dynamic(0xF3EEFB, 0x2A2140)
    static let noteFill = Color.dynamic(0xF7F9FA, 0x1D262D)
    static let star = Color.dynamic(0xD97706, 0xFBBF24)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }

    /// 白天／夜間各一個值，由 AppKit 依目前外觀決定。
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
    }
}

/// 外觀設定：白天、夜間或跟隨系統。存在這台 Mac 上，不跟著備份檔走。
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    static let storageKey = "appearance"

    var label: String {
        switch self {
        case .system: return L10n.Settings.appearanceSystem
        case .light: return L10n.Settings.appearanceLight
        case .dark: return L10n.Settings.appearanceDark
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    @MainActor func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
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
    var fill: Color = Theme.accentFill
    var foreground: Color = .white
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(foreground)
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
            .background(RoundedRectangle(cornerRadius: 10).fill(configuration.isPressed ? Theme.chipFill : Theme.card))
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
            .foregroundStyle(selected ? Theme.inverse : Theme.body)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Capsule().fill(selected ? Theme.ink : Theme.card))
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
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Theme.accentSoft : Theme.card))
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

/// 各頁頂端的大標題與說明。
struct PageHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 26, weight: .bold)).foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle).font(.system(size: 13)).foregroundStyle(Theme.subtle)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 有標題的白色卡片區塊，取代系統的 GroupBox。
struct SectionCard<Content: View>: View {
    let title: String
    var icon: String?
    var subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if let icon { Image(systemName: icon).foregroundStyle(Theme.accent) }
                    Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                }
                if let subtitle {
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Theme.subtle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
        .card(padding: 20)
    }
}

/// 提示框：一般、成功、警告。
struct Callout: View {
    enum Tone { case info, ok, warn }
    let text: String
    var tone: Tone = .info

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).foregroundStyle(fg)
            Text(text).font(.system(size: 13)).foregroundStyle(Theme.body)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(bg))
    }

    private var icon: String {
        switch tone {
        case .info: return "info.circle.fill"
        case .ok: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        }
    }
    private var fg: Color {
        switch tone {
        case .info: return Theme.accent
        case .ok: return Theme.good
        case .warn: return Theme.warn
        }
    }
    private var bg: Color {
        switch tone {
        case .info: return Theme.accentSoft
        case .ok: return Theme.accentSoft
        case .warn: return Theme.warnSoft
        }
    }
}

/// 設定頁的一列：左邊標題（可加說明），右邊控制項。
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13)).foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(Theme.subtle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
    }
}

/// 帶樣式的單行輸入框。
struct ThemedField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void = {}

    var body: some View {
        TextField(placeholder, text: $text, prompt: Text(placeholder))
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.fieldBorder))
            .onSubmit(onSubmit)
    }
}

/// 頁內的子分頁切換（膠囊樣式）。
struct SubTabs<T: Hashable & Identifiable>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let on = item == selection
                Button { selection = item } label: {
                    Text(title(item))
                        .font(.system(size: 13, weight: on ? .bold : .regular))
                        .foregroundStyle(on ? Theme.ink : Theme.subtle)
                        .padding(.horizontal, 14).frame(height: 30)
                        .background(Capsule().fill(on ? Theme.card : .clear))
                        .overlay(Capsule().strokeBorder(on ? Theme.border : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.chipFill))
    }
}
