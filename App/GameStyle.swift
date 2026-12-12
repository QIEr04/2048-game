import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

struct GameStyle {
    let dark: Bool
    var paper: Color { Color(rgb: dark ? 0x18231B : 0xF8F6EF) }
    var ink: Color { Color(rgb: dark ? 0xF6F6ED : 0x2C392C) }
    var surface: Color { Color(rgb: dark ? 0x2C392C : 0xFFFFFF) }
    var board: Color { Color(rgb: dark ? 0x354738 : 0xC1C5B5) }
    var primary: Color { Color(rgb: dark ? 0xDFE9DA : 0x304E3B) }
    var onPrimary: Color { Color(rgb: dark ? 0x18231B : 0xFFFFFF) }

    // Index = log2(value) - 1. Each power has its own swatch.
    static let colors = [
        0xEBEBD9, 0xDCE4BD, 0xA3BF82, 0x52774A, 0x397453,
        0x276153, 0x986620, 0xA85B1F, 0xA94C25, 0xA13B24,
        0xB92F48, 0x933777, 0x6543AB, 0x3156AB, 0x006B71,
        0x236437, 0x78429A, 0x9D442E, 0x275477, 0x884560,
        0x524183, 0x006556, 0x8E4617, 0x882F46, 0x365190,
        0x465E29, 0x6F395E, 0x304770, 0x1A5644, 0x522A45,
    ]

    static func tile(_ value: Int) -> Color {
        guard value > 0 else { return .white.opacity(0.24) }
        let tier = value.trailingZeroBitCount - 1
        return Color(rgb: colors[min(max(tier, 0), colors.count - 1)])
    }
}

struct TileFace: View {
    let value: Int
    let side: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
        ZStack {
            shape.fill(GameStyle.tile(value))
            if value >= 2048 {
                shape.inset(by: 3).stroke(.white.opacity(0.45), lineWidth: 1)
                VStack {
                    Image(systemName: value >= 32768 ? "crown.fill" : "sparkle")
                        .font(.system(size: side * 0.16, weight: .bold))
                        .foregroundStyle(Color(rgb: 0xFFE7A4))
                    Spacer()
                    HStack(spacing: 3) {
                        ForEach(0..<((value.trailingZeroBitCount - 11) % 5 + 1), id: \.self) { _ in
                            Circle().fill(.white.opacity(0.8)).frame(width: 3, height: 3)
                        }
                    }
                }.padding(.vertical, side * 0.12)
            }
            Text(String(value))
                .font(.system(size: side * (value >= 1024 ? 0.32 : 0.43),
                              weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.35)
                .foregroundStyle(value <= 8 ? Color(rgb: 0x283626) : .white)
                .padding(.horizontal, side * 0.075)
        }
        .frame(width: side, height: side)
    }
}
