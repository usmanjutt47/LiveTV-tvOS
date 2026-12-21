import SwiftUI

enum Theme {
    static let background = Color(red: 0.05, green: 0.05, blue: 0.07)
    static let surface = Color(red: 0.12, green: 0.12, blue: 0.15)
    static let accent = Color(red: 0.92, green: 0.16, blue: 0.24)
    static let secondary = Color.white.opacity(0.6)
    static let margin: CGFloat = 80
}

/// Netflix-style focus: lift, scale and glow when the focus engine lands on the item.
struct FocusLiftStyle: ButtonStyle {
    var scale: CGFloat = 1.1
    func makeBody(configuration: Configuration) -> some View {
        FocusLiftBody(configuration: configuration, scale: scale)
    }
    private struct FocusLiftBody: View {
        let configuration: ButtonStyleConfiguration
        let scale: CGFloat
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .scaleEffect(focused ? scale : 1)
                .shadow(color: .black.opacity(focused ? 0.6 : 0), radius: 24, y: 14)
                .opacity(configuration.isPressed ? 0.85 : 1)
                .animation(.easeOut(duration: 0.18), value: focused)
        }
    }
}

struct PillButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, prominent: prominent)
    }
    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(focused ? Color.black : .white)
                .padding(.horizontal, 36).padding(.vertical, 18)
                .background(Capsule().fill(focused ? Color.white : (prominent ? Theme.accent : Color.white.opacity(0.18))))
                .scaleEffect(focused ? 1.08 : 1)
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 38, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.margin)
    }
}

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: symbol).font(.system(size: 90)).foregroundStyle(Theme.secondary)
            Text(title).font(.title2.bold())
            Text(message).font(.title3).foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 900)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(60)
    }
}
