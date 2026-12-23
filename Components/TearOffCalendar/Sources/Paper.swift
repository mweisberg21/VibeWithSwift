import SwiftUI

extension Color {
    static func paper(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.125) : .white
    }
}

struct SheetOutline: Shape {
    static let corner: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        let r = min(Self.corner, rect.width / 2, rect.height / 2)
        var path = Path()
        path.move(to: rect.origin)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r,
                    startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r,
                    startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.closeSubpath()
        return path
    }
}

struct PaperStack: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SheetOutline.corner)
        ZStack {
            ForEach((0...2).reversed(), id: \.self) { layer in
                shape.fill(Color.paper(scheme))
                    .overlay(shape.strokeBorder(.primary.opacity(0.10), lineWidth: 0.5))
                    .padding(.horizontal, CGFloat(layer) * 1.8)
                    .offset(y: CGFloat(layer) * 2)
            }
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.045), radius: 2, y: 2)
        .shadow(color: .black.opacity(0.085), radius: 13, y: 9)
    }
}

struct BindingStrip: View {
    var body: some View {
        Canvas { context, size in
            var seam = Path()
            seam.move(to: CGPoint(x: 1, y: size.height - 1))
            seam.addLine(to: CGPoint(x: size.width - 1, y: size.height - 1))
            context.stroke(seam, with: .color(.primary.opacity(0.22)),
                           style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1.5, 5]))
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}
