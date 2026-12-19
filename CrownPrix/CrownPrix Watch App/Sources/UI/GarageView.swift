import SwiftUI

/// Car customisation. The body colour is free; the other picks are shown but
/// locked without Pro.
struct GarageView: View {
    @ObservedObject private var pro = ProStore.shared
    @State private var style = CarStyle.saved
    @State private var showsPro = false

    var body: some View {
        List {
            Section {
                CarPreviewView(style: style.allowed(isPro: pro.isPro))
                    .frame(width: 34, height: 68)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.35)))
                    .listRowBackground(Color.clear)
            }

            Section("Body") {
                swatches(CarColor.allCases, isFree: true, selected: style.body, color: \.swiftUIColor) { style.body = $0 }
            }

            if !pro.isPro {
                Section {
                    Button { showsPro = true } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "crown.fill")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Unlock Pro").font(.headline)
                                Text("Helmet, livery and number")
                                    .font(.caption2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .foregroundStyle(.white)
                    }
                    .listRowBackground(RoundedRectangle(cornerRadius: 12).fill(.red))
                }
            }

            Section {
                swatches(HelmetColor.allCases, selected: style.allowed(isPro: pro.isPro).helmet, color: \.swiftUIColor) { style.helmet = $0 }
            } header: {
                proHeader("Helmet")
            }
            Section {
                if pro.isPro {
                    Picker("Livery", selection: $style.livery) {
                        ForEach(Livery.allCases) { Text($0.title).tag($0) }
                    }
                } else {
                    lockedRow("Livery", value: Livery.plain.title)
                }
                if pro.isPro, style.livery != .plain {
                    swatches(CarColor.allCases, selected: style.accent, color: \.swiftUIColor) { style.accent = $0 }
                }
            } header: {
                proHeader("Livery")
            }
            Section {
                if pro.isPro {
                    Picker("Number", selection: $style.number) {
                        Text("None").tag(Int?.none)
                        ForEach(1...99, id: \.self) { Text("\($0)").tag(Int?.some($0)) }
                    }
                } else {
                    lockedRow("Number", value: "None")
                }
            } header: {
                proHeader("Number")
            }
        }
        .navigationTitle("Garage")
        .navigationDestination(isPresented: $showsPro) { ProView() }
        #if SCREENSHOTS
        .task {
            if ScreenshotMode.screenName == "garage-pro" { showsPro = true }
            // Clip for the iPhone's Pro tab: tries on one Pro look after another.
            guard ScreenshotMode.screenName == "garage-demo" else { return }
            let looks: [CarStyle] = [
                CarStyle(body: .blue, helmet: .yellow, livery: .stripe, accent: .white, number: 71),
                CarStyle(body: .blue, helmet: .white, livery: .wings, accent: .orange, number: 14),
                CarStyle(body: .blue, helmet: .orange, livery: .stripe, accent: .orange, number: 8),
                CarStyle(body: .blue, helmet: .red, livery: .wings, accent: .white, number: 27),
                CarStyle(body: .blue, helmet: .pink, livery: .stripe, accent: .pink, number: 4),
                CarStyle(body: .blue, helmet: .green, livery: .wings, accent: .red, number: 99),
            ]
            while !Task.isCancelled {
                for look in looks {
                    style = look
                    try? await Task.sleep(for: .seconds(1.2))
                }
            }
        }
        #endif
        .onChange(of: style) { _, newValue in
            CarStyle.saved = newValue
        }
    }

    @ViewBuilder
    private func proHeader(_ title: String) -> some View {
        if pro.isPro {
            Text(title)
        } else {
            Label(title, systemImage: "lock.fill")
        }
    }

    private func lockedRow(_ title: String, value: String) -> some View {
        Button { showsPro = true } label: {
            VStack(alignment: .leading) {
                Text(title)
                Text(value).font(.footnote).foregroundStyle(.secondary)
            }
            .opacity(0.5)
        }
    }

    private func swatches<Item: Identifiable & Equatable>(
        _ items: [Item],
        isFree: Bool = false,
        selected: Item,
        color: KeyPath<Item, Color>,
        pick: @escaping (Item) -> Void
    ) -> some View {
        let isOpen = isFree || pro.isPro
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 30))], spacing: 8) {
            ForEach(items) { item in
                Circle()
                    .fill(item[keyPath: color])
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 1))
                    .overlay {
                        if item == selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .shadow(radius: 1)
                        }
                    }
                    .onTapGesture { if isOpen { pick(item) } else { showsPro = true } }
            }
        }
        .opacity(isOpen ? 1 : 0.4)
        .padding(.vertical, 4)
    }
}

/// Faithful SwiftUI replica of the SpriteKit CarNode, rotated so the nose points up.
/// Uses the exact same coordinates from CarNode.swift, transformed by 90° CCW.
struct CarPreviewView: View {
    var style: CarStyle

    var body: some View {
        Canvas { context, size in
            // SpriteKit car faces +x. Rotate 90° CCW so nose points up in SwiftUI.
            // Mapping: canvas_x = -sk_y * s + w/2,  canvas_y = -sk_x * s + h/2
            let scale = min(size.width / 7.0, size.height / 15.6)

            func pt(_ sx: CGFloat, _ sy: CGFloat) -> CGPoint {
                CGPoint(x: -sy * scale + size.width / 2,
                        y: -sx * scale + size.height / 2)
            }

            func skRect(_ sx: CGFloat, _ sy: CGFloat, _ sw: CGFloat, _ sh: CGFloat) -> Path {
                var p = Path()
                p.move(to: pt(sx, sy))
                p.addLine(to: pt(sx + sw, sy))
                p.addLine(to: pt(sx + sw, sy + sh))
                p.addLine(to: pt(sx, sy + sh))
                p.closeSubpath()
                return p
            }

            let wheel = Color(white: 0.15)
            let color = style.body.swiftUIColor
            let wingColor = style.livery == .wings ? style.accent.swiftUIColor : color

            // Rear wheels
            context.fill(skRect(-6.0, -2.9, 3.0, 1.2), with: .color(wheel))
            context.fill(skRect(-6.0, 1.7, 3.0, 1.2), with: .color(wheel))

            // Rear wing
            context.fill(skRect(-7.0, -3.3, 0.8, 6.6), with: .color(wingColor))

            // Body
            var body = Path()
            body.move(to: pt(7, 0))
            body.addLine(to: pt(4.5, 1.0))
            body.addLine(to: pt(-4, 1.3))
            body.addLine(to: pt(-6, 0.8))
            body.addLine(to: pt(-6, -0.8))
            body.addLine(to: pt(-4, -1.3))
            body.addLine(to: pt(4.5, -1.0))
            body.closeSubpath()
            context.fill(body, with: .color(color))

            // Front wheels
            context.fill(skRect(2.25, -2.5, 2.5, 1.0), with: .color(wheel))
            context.fill(skRect(2.25, 1.5, 2.5, 1.0), with: .color(wheel))

            // Front wing
            context.fill(skRect(5.5, -3.0, 0.8, 6.0), with: .color(wingColor))

            if style.livery == .stripe {
                context.fill(skRect(-5.5, -0.3, 11.5, 0.6), with: .color(style.accent.swiftUIColor))
            }

            // Cockpit
            let cc = pt(-1.5, 0)
            let r = 1.0 * scale
            context.fill(
                Path(ellipseIn: CGRect(x: cc.x - r, y: cc.y - r, width: r * 2, height: r * 2)),
                with: .color(style.helmet.swiftUIColor)
            )

            if let number = style.number {
                context.draw(
                    Text("\(number)")
                        .font(.system(size: 1.8 * scale, weight: .bold, design: .rounded))
                        .foregroundStyle(style.numberColor),
                    at: pt(-3.6, 0)
                )
            }
        }
    }
}
