import SwiftUI

extension Color {
    static let accentGold = Color(red: 0.98, green: 0.78, blue: 0.36)
    static let ink = Color(red: 0.05, green: 0.05, blue: 0.06)
}

struct ScoreColor {
    static func color(for score: Int) -> Color {
        switch score {
        case 85...: return .green
        case 70..<85: return .accentGold
        default: return .orange
        }
    }
}

struct FocusReticle: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color.accentGold, lineWidth: 1.5)
                .frame(width: 74, height: 74)
            Rectangle()
                .fill(Color.accentGold)
                .frame(width: 1, height: 12)
            Rectangle()
                .fill(Color.accentGold)
                .frame(width: 12, height: 1)
        }
        .shadow(color: .black.opacity(0.4), radius: 4)
    }
}
