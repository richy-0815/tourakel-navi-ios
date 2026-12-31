import SwiftUI

enum Look {
    static let green = Color("AccentColor")
    static let greenSoft = Color("AccentColor").opacity(0.16)
    static let star = Color(red: 0.95, green: 0.69, blue: 0.12)
    static let danger = Color(red: 0.75, green: 0.22, blue: 0.17)
}

struct RoundIcon: View {
    let systemName: String
    var size: CGFloat = 50
    var tint: Color = Look.green
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().stroke(tint.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }
}

struct IconBadge: View {
    let systemName: String
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundColor(Look.green)
            .frame(width: size, height: size)
            .background(Look.greenSoft, in: Circle())
    }
}

struct StatView: View {
    let value: String
    let label: String
    var accent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 24, weight: .heavy)).foregroundColor(accent ? Look.green : .primary)
            Text(label).font(.caption).foregroundColor(.secondary)
        }
    }
}
