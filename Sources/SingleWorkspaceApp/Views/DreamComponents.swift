import AppKit
import SingleWorkspaceCore
import SwiftUI

private enum CopycatBrandAsset {
    static let markImage: NSImage? = {
        if let url = Bundle.main.url(forResource: "CopycatMark", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        if let url = Bundle.module.url(forResource: "CopycatMark", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return nil
    }()
}

/// Geometric cat head shape shared by CopycatMark (primary + twin-copy echo).
private struct CopycatHeadShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        let cy = rect.midY
        // Y-down SwiftUI coordinates mapped from normalized [-0.5...0.5]
        func pt(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: cx + nx * w, y: cy - ny * h)
        }

        var path = Path()
        path.move(to: pt(0.0, 0.25))
        path.addCurve(to: pt(0.25, 0.46), control1: pt(0.11, 0.25), control2: pt(0.18, 0.40))
        path.addQuadCurve(to: pt(0.37, 0.42), control: pt(0.33, 0.52))
        path.addCurve(to: pt(0.45, 0.04), control1: pt(0.43, 0.30), control2: pt(0.46, 0.18))
        path.addCurve(to: pt(0.0, -0.40), control1: pt(0.45, -0.22), control2: pt(0.26, -0.40))
        path.addCurve(to: pt(-0.45, 0.04), control1: pt(-0.26, -0.40), control2: pt(-0.45, -0.22))
        path.addCurve(to: pt(-0.37, 0.42), control1: pt(-0.46, 0.18), control2: pt(-0.43, 0.30))
        path.addQuadCurve(to: pt(-0.25, 0.46), control: pt(-0.33, 0.52))
        path.addCurve(to: pt(0.0, 0.25), control1: pt(-0.18, 0.40), control2: pt(-0.11, 0.25))
        path.closeSubpath()
        return path
    }
}

/// Quirky Copycat brand mark rendered from the bundled Nano Banana sculptural emblem (with vector fallback).
struct CopycatMark: View {
    var size: CGFloat = 20
    @Environment(\.dream) private var p

    var body: some View {
        if let nsImg = CopycatBrandAsset.markImage {
            Image(nsImage: nsImg)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .strokeBorder(p.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 0.75)
                )
                .accessibilityHidden(true)
        } else {
            let head = size * 0.86
            ZStack {
                CopycatHeadShape()
                    .fill(p.accent.opacity(p.isDark ? 0.28 : 0.22))
                    .overlay(
                        CopycatHeadShape()
                            .stroke(p.accent.opacity(0.65), lineWidth: max(0.75, size * 0.045))
                    )
                    .frame(width: head * 0.94, height: head * 0.94)
                    .offset(x: size * 0.13, y: -size * 0.09)

                ZStack {
                    CopycatHeadShape()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xFF7B33), p.accent, Color(hex: 0xD64A0E)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Circle()
                        .fill(Color.white)
                        .frame(width: max(2.4, head * 0.19), height: max(2.4, head * 0.19))
                        .overlay(
                            Circle()
                                .fill(Color(hex: 0x16171B))
                                .frame(width: max(1.3, head * 0.115), height: max(1.3, head * 0.115))
                                .offset(x: head * 0.015)
                        )
                        .offset(x: -head * 0.165, y: -head * 0.02)
                    Path { path in
                        let w = head * 0.19
                        let h = head * 0.09
                        path.move(to: CGPoint(x: 0, y: h))
                        path.addQuadCurve(to: CGPoint(x: w, y: h), control: CGPoint(x: w * 0.5, y: 0))
                    }
                    .stroke(Color(hex: 0x16171B), style: StrokeStyle(lineWidth: max(1.15, head * 0.075), lineCap: .round))
                    .frame(width: head * 0.19, height: head * 0.10)
                    .offset(x: head * 0.17, y: -head * 0.025)
                }
                .frame(width: head, height: head)
                .offset(x: -size * 0.06, y: size * 0.05)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        }
    }
}

/// 22x22 rounded-6 source tile (Dream `.ha-logo`).
struct SourceTile: View {
    let source: SourceKind
    var harness: AgentHarness? = nil
    var size: CGFloat = 22
    @Environment(\.dream) private var p

    private var iconName: String {
        switch source {
        case .orca:
            switch harness {
            case .claude: "sparkle"
            case .codex: "terminal"
            case .antigravity: "cpu"
            case .opencode: "chevron.left.forwardslash.chevron.right"
            default: "waveform.path.ecg"
            }
        case .teams: "bubble.left.and.text.bubble.right.fill"
        case .outlook: "envelope.fill"
        case .whatsapp: "phone.bubble.fill"
        case .gmail: "envelope.open.fill"
        }
    }

    private var glyphColor: Color {
        switch source {
        case .orca:
            harness == .claude ? p.brandClaude : p.brandOrca
        case .teams: p.brandTeams
        case .outlook: p.brandOutlook
        case .whatsapp: p.brandWhatsApp
        case .gmail: p.brandGmail
        }
    }

    var body: some View {
        Image(systemName: iconName)
            .font(.system(size: size * 0.52, weight: .medium))
            .foregroundStyle(glyphColor)
            .frame(width: size, height: size)
            .background(p.appBg)
            .clipShape(RoundedRectangle(cornerRadius: max(4, size * 0.27), style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: max(4, size * 0.27), style: .continuous)
                    .strokeBorder(p.line, lineWidth: 1)
            )
    }
}

/// 12x12 Dream `.gl` status glyph:
/// - waiting: solid vermilion
/// - working: half-filled vermilion + 1.6s breathing pulse
/// - blocked: hollow vermilion ring
/// - later: dashed faint circle
/// - queued: hollow faint ring
/// - done: solid faint circle
struct StatusGlyph: View {
    let state: AgentRunState
    var size: CGFloat = 11
    @Environment(\.dream) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        ZStack {
            switch state {
            case .waiting:
                Circle().fill(p.accent)
            case .working:
                Circle().strokeBorder(p.accent, lineWidth: 1.5)
                HalfCircleRight()
                    .fill(p.accent)
                    .padding(1.5)
                    .opacity(breathing ? 0.42 : 1.0)
                    .onAppear {
                        guard !reduceMotion else { return }
                        withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                            breathing = true
                        }
                    }
            case .blocked:
                Circle().strokeBorder(p.accent, lineWidth: 1.5)
            case .later:
                Circle().stroke(p.faint, style: StrokeStyle(lineWidth: 1.4, dash: [2.2, 2.0]))
            case .queued:
                Circle().strokeBorder(p.faint, lineWidth: 1.4)
            case .done:
                Circle().fill(p.faint)
            }
        }
        .frame(width: size, height: size)
    }
}

private struct HalfCircleRight: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: min(rect.width, rect.height) / 2,
            startAngle: .degrees(-90),
            endAngle: .degrees(90),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

/// Crisp inline mono keycap (`⌘K`, `E`, `L`, `Z`, `ESC`).
struct KeycapBadge: View {
    let key: String
    var highlighted: Bool = false
    @Environment(\.dream) private var p

    var body: some View {
        Text(key)
            .font(DreamFont.mono(10, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(highlighted ? Color.white : p.dim)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(highlighted ? p.accent : p.wash)
            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .strokeBorder(highlighted ? p.accent : p.lineStrong, lineWidth: 1)
            )
    }
}

/// Deterministic pastel circular initials avatar (20–26pt).
struct AvatarCircle: View {
    let name: String
    var isUser: Bool = false
    var size: CGFloat = 22
    @Environment(\.dream) private var p

    private static let lightGrounds: [Color] = [
        Color(hex: 0xD9D3F5),
        Color(hex: 0xCFE3DC),
        Color(hex: 0xF6D9C8),
        Color(hex: 0xE6E4F0)
    ]

    private var initials: String {
        let parts = name.split(separator: " ")
        if parts.count >= 2 {
            return "\(parts[0].prefix(1))\(parts[1].prefix(1))".uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }

    private var bg: Color {
        if isUser { return p.isDark ? p.dim : Color(hex: 0x3B3D44) }
        if p.isDark { return p.washStrong }
        let hash = abs(name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) })
        return Self.lightGrounds[hash % Self.lightGrounds.count]
    }

    private var fg: Color {
        if isUser { return p.isDark ? p.appBg : .white }
        return p.text
    }

    var body: some View {
        Text(initials)
            .font(DreamFont.mono(size * 0.38, weight: .medium))
            .foregroundStyle(fg)
            .frame(width: size, height: size)
            .background(bg)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(p.line, lineWidth: 1))
    }
}

/// Small circular icon button with hover affordance.
struct CircleActionButton: View {
    let icon: String
    let tooltip: String
    let action: () -> Void
    @Environment(\.dream) private var p
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hovered ? p.text : p.dim)
                .frame(width: 27, height: 27)
                .background(hovered ? p.washStrong : Color.clear)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(hovered ? p.lineStrong : p.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            withAnimation(DreamMotion.micro) { hovered = isHovering }
        }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}
