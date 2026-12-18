import StoreKit
import SwiftUI

struct ProView: View {
    @ObservedObject private var store = ProStore.shared
    @Environment(\.purchase) private var purchase
    @State private var isWorking = false

    private let features: [(icon: String, title: String, detail: String)] = [
        ("map.fill", "More circuits", "Race the circuits beyond the current season calendar."),
        ("chart.xyaxis.line", "Detailed analysis", "Break down every lap and sector on your iPhone."),
        ("paintbrush.fill", "Make it yours", "Car colour, helmet colour, livery and race number."),
    ]

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.red)
                    Text("Crown Prix Pro")
                        .font(.title2.bold())
                    Text(store.isPro ? "Thanks for your support. Pro is unlocked." : "One purchase. Yours forever.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            Section {
                ForEach(features, id: \.title) { feature in
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(feature.title).font(.headline)
                            Text(feature.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: feature.icon).foregroundStyle(.red)
                    }
                }
            }

            Section {
                if store.isPro {
                    Label("Pro unlocked", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    Button {
                        buy()
                    } label: {
                        HStack {
                            Text("Unlock Pro")
                            Spacer()
                            if isWorking {
                                ProgressView()
                            } else {
                                Text(store.product?.displayPrice ?? "—")
                            }
                        }
                        .font(.headline)
                    }
                    .disabled(store.product == nil || isWorking)
                }
                Button("Restore Purchases") {
                    Task {
                        isWorking = true
                        await store.restore()
                        isWorking = false
                    }
                }
                .disabled(isWorking)
            } footer: {
                Text("Pro also unlocks on your Apple Watch.")
            }
        }
        .navigationTitle("Pro")
        .task { if store.product == nil { await store.loadProduct() } }
        .alert("Purchase failed", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private func buy() {
        guard let product = store.product else { return }
        Task {
            isWorking = true
            defer { isWorking = false }
            do {
                await store.complete(try await purchase(product))
            } catch {
                store.errorMessage = error.localizedDescription
            }
        }
    }
}

#Preview {
    NavigationStack { ProView() }
        .preferredColorScheme(.dark)
        .tint(.red)
}
