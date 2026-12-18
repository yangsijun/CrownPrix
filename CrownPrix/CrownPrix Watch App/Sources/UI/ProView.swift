import StoreKit
import SwiftUI

struct ProView: View {
    @ObservedObject private var store = ProStore.shared
    @State private var isWorking = false
    /// Set once a purchase here ends without Pro. The watch store can refuse
    /// an account the phone accepts ("Account Not In This Store"), and that
    /// system alert may come back as a cancel, so any unfinished attempt
    /// points to the iPhone, whose purchase unlocks this watch too.
    @State private var attemptFailed = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "crown.fill")
                    .font(.title2)
                    .foregroundStyle(.red)
                Text("Crown Prix Pro")
                    .font(.headline)

                if store.isPro {
                    Label("Unlocked", systemImage: "checkmark.seal.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                } else {
                    Text("More circuits, detailed analysis and more ways to make your car yours.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button {
                        Task {
                            isWorking = true
                            await store.purchase()
                            isWorking = false
                            if !store.isPro { attemptFailed = true }
                        }
                    } label: {
                        if isWorking {
                            ProgressView()
                        } else {
                            Text(store.product.map { "Unlock · \($0.displayPrice)" } ?? "Unlock")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(store.product == nil || isWorking)

                    if attemptFailed {
                        Label("Couldn't buy here? Buy Pro in the iPhone app. It unlocks this watch too.",
                              systemImage: "iphone")
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                    } else {
                        Text("You can also unlock it in the iPhone app.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }

                Button("Restore") {
                    Task {
                        isWorking = true
                        await store.restore()
                        isWorking = false
                    }
                }
                .font(.footnote)
                .disabled(isWorking)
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
            Text((store.errorMessage ?? "") + "\n\nYou can also buy Pro in the iPhone app. It unlocks this watch too.")
        }
    }
}

#Preview {
    NavigationStack { ProView() }
}
