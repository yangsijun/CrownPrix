import StoreKit
import SwiftUI

struct ProView: View {
    @ObservedObject private var store = ProStore.shared
    @State private var isWorking = false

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

                    Text("You can also unlock it in the iPhone app.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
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
            Text(store.errorMessage ?? "")
        }
    }
}

#Preview {
    NavigationStack { ProView() }
}
