import SwiftUI

struct Card<Content: View>: View {
    var content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.5))
            .textCase(.uppercase)
            .kerning(1.2)
    }
}

struct BigButton: View {
    let title: String
    var subtitle: String? = nil
    var color: Color = Color(red: 0.36, green: 0.86, blue: 0.72)
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(title).font(.system(size: 16, weight: .bold, design: .rounded))
                if let subtitle {
                    Text(subtitle).font(.system(size: 11, weight: .medium)).opacity(0.75)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(enabled ? color.opacity(0.22) : Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(enabled ? color.opacity(0.6) : Color.white.opacity(0.08), lineWidth: 1)
            )
            .foregroundStyle(enabled ? color : Color.white.opacity(0.35))
        }
        .disabled(!enabled)
    }
}

struct LogConsole: View {
    let logs: [LogLine]
    @State private var autoScroll = true

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(logs) { line in
                        HStack(alignment: .top, spacing: 6) {
                            Text(line.time)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.3))
                            Text(line.text)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(line.incoming
                                                 ? Color(red: 0.55, green: 0.85, blue: 1.0)
                                                 : Color.white.opacity(0.75))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .id(line.id)
                    }
                }
                .padding(10)
            }
            .frame(height: 190)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.45)))
            .onChange(of: logs.count) { _, _ in
                if autoScroll, let last = logs.last {
                    withAnimation(.linear(duration: 0.15)) { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }
}

struct StatusDot: View {
    let ok: Bool
    var body: some View {
        Circle()
            .fill(ok ? Color(red: 0.36, green: 0.86, blue: 0.72) : Color.orange)
            .frame(width: 8, height: 8)
            .shadow(color: (ok ? Color.green : Color.orange).opacity(0.8), radius: 4)
    }
}
