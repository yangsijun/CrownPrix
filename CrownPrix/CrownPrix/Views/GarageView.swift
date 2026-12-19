import SwiftUI

/// Car customisation, kept in step with the watch's garage. The body colour is
/// free; the other picks are shown but locked without Pro.
struct GarageView: View {
    @ObservedObject private var pro = ProStore.shared
    @State private var style = CarStyle.saved
    @State private var showsPro = false
    @State private var numberText = CarStyle.saved.number.map(String.init) ?? ""
    @FocusState private var isTypingNumber: Bool
    /// Moves when a pick arrives from the watch.
    @AppStorage(CarStyle.changedAtKey) private var changedAt = 0.0

    private var shown: CarStyle { style.allowed(isPro: pro.isPro) }

    var body: some View {
        List {
            Section {
                swatches(CarColor.allCases, isFree: true, selected: style.body, color: \.swiftUIColor) { style.body = $0 }
            } header: {
                Text("Body")
            } footer: {
                Text("Your car on Apple Watch changes too.")
            }

            if !pro.isPro {
                Section {
                    Button { showsPro = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "crown.fill").font(.title2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Unlock Pro").font(.headline)
                                Text("Helmet, livery and number").font(.subheadline)
                            }
                        }
                        .foregroundStyle(.white)
                    }
                    .listRowBackground(Color.red)
                }
            }

            Section {
                swatches(HelmetColor.allCases, selected: shown.helmet, color: \.swiftUIColor) { style.helmet = $0 }
            } header: {
                proHeader("Helmet")
            }
            Section {
                if pro.isPro {
                    Picker("Livery", selection: $style.livery) {
                        ForEach(Livery.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if style.livery != .plain {
                        swatches(CarColor.allCases, selected: style.accent, color: \.swiftUIColor) { style.accent = $0 }
                    }
                } else {
                    lockedRow("Livery", value: Livery.plain.title)
                }
            } header: {
                proHeader("Livery")
            }
            Section {
                if pro.isPro {
                    LabeledContent("Number") {
                        TextField("None", text: $numberText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($isTypingNumber)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { isTypingNumber = true }
                } else {
                    lockedRow("Number", value: "None")
                }
            } header: {
                proHeader("Number")
            }
        }
        // Outside the list, so the car stays in view while picking.
        .safeAreaInset(edge: .top, spacing: 0) {
            CarPreviewView(style: shown)
                .frame(width: 81, height: 180)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 24).fill(Color(white: 0.35)))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .background(.black)
                .accessibilityHidden(true)
        }
        .navigationTitle("Garage")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showsPro) { ProView() }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            // The number pad has no return key.
            if isTypingNumber {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isTypingNumber = false }
                }
            }
        }
        #if SCREENSHOTS
        .task { if ProcessInfo.processInfo.environment["CP_SCREEN"] == "garage-number" { isTypingNumber = true } }
        #endif
        .onChange(of: numberText) { _, text in
            // 1 to 99 without a leading zero; empty means no number.
            let digits = text.filter { "0123456789".contains($0) }.drop { $0 == "0" }.prefix(2)
            if digits != text { numberText = String(digits) }
            style.number = Int(digits)
        }
        .onChange(of: style.number) { _, number in numberText = number.map(String.init) ?? "" }
        .onChange(of: style) { _, newValue in
            // A pick that came from the watch is already saved.
            guard newValue != CarStyle.saved else { return }
            CarStyle.saved = newValue
            PhoneConnectivityManager.shared.sendCarStyle()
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
            LabeledContent(title, value: value)
        }
        .foregroundStyle(.primary)
        .opacity(0.5)
    }

    private func swatches<Item: Identifiable & Equatable & RawRepresentable<String>>(
        _ items: [Item],
        isFree: Bool = false,
        selected: Item,
        color: KeyPath<Item, Color>,
        pick: @escaping (Item) -> Void
    ) -> some View {
        let isOpen = isFree || pro.isPro
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8)) {
            ForEach(items) { item in
                Button { if isOpen { pick(item) } else { showsPro = true } } label: {
                    Circle()
                        .fill(item[keyPath: color])
                        .frame(width: 32, height: 32)
                        .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 1))
                        .overlay {
                            if item == selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(["white", "silver", "yellow"].contains(item.rawValue) ? .black : .white)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                // Plain, so each swatch takes its own taps inside a list row.
                .buttonStyle(.plain)
                .accessibilityLabel(item.rawValue.capitalized)
                .accessibilityAddTraits(item == selected ? .isSelected : [])
            }
        }
        .opacity(isOpen ? 1 : 0.4)
    }
}

#Preview {
    NavigationStack { GarageView() }
        .preferredColorScheme(.dark)
        .tint(.red)
}
