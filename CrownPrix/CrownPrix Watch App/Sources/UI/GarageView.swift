import SwiftUI

/// Car customisation. The body colour is free; the other picks are shown but
/// locked without Pro.
struct GarageView: View {
    @ObservedObject private var pro = ProStore.shared
    @State private var style = CarStyle.saved
    @State private var showsPro = false
    @State private var showsKeypad = false
    /// Moves when a pick arrives from the iPhone.
    @AppStorage(CarStyle.changedAtKey) private var changedAt = 0.0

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
                    Button { showsKeypad = true } label: {
                        VStack(alignment: .leading) {
                            Text("Number")
                            Text(style.number.map(String.init) ?? "None").font(.footnote).foregroundStyle(.secondary)
                        }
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
        .sheet(isPresented: $showsKeypad) { NumberKeypad(number: $style.number) }
        #if SCREENSHOTS
        .task {
            if ScreenshotMode.screenName == "garage-pro" { showsPro = true }
            if ScreenshotMode.screenName == "garage-number" { showsKeypad = true }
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
            // A pick that came from the iPhone is already saved.
            guard newValue != CarStyle.saved else { return }
            CarStyle.saved = newValue
            WatchConnectivityManager.shared.sendCarStyle()
        }
        .onChange(of: changedAt) { style = CarStyle.saved }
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
