import StoreKit
import SwiftUI

struct ProView: View {
    @ObservedObject private var store = ProStore.shared
    @Environment(\.purchase) private var purchase
    @State private var isWorking = false

    private struct Feature: Identifiable {
        let clip: String
        let title: String
        let detail: String
        var id: String { clip }
    }

    private let features = [
        Feature(clip: "pro-circuits", title: "4 more circuits",
                detail: TrackRegistry.allTracks.filter(\.isPro).map(\.displayName).joined(separator: " · ")),
        Feature(clip: "pro-analysis", title: "Lap analysis",
                detail: "See where you gained and lost time, sector by sector, on your iPhone."),
        Feature(clip: "pro-garage", title: "Make it yours",
                detail: "Car and helmet colours, liveries and your race number."),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                hero
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(features) { card($0) }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)

                if store.isPro { restoreButton }
            }
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.isPro { purchaseBar }
        }
        .navigationTitle("Pro")
        .navigationBarTitleDisplayMode(.inline)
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

    private var hero: some View {
        LoopingClip(name: "pro-hero")
            .aspectRatio(416.0 / 240.0, contentMode: .fit)
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.35), .black], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 6) {
                    Label("Crown Prix Pro", systemImage: "crown.fill")
                        .font(.largeTitle.bold())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    if store.isPro {
                        Label("Pro unlocked. Thanks for your support.", systemImage: "checkmark.seal.fill")
                            .font(.subheadline)
                            .foregroundStyle(.green)
                    } else {
                        Text("More circuits. Deeper analysis. Your own car.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
            }
            .frame(maxWidth: 600)
    }

    private func card(_ feature: Feature) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            LoopingClip(name: feature.clip)
                .aspectRatio(416.0 / 496.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.15), lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                Text(feature.title).font(.title3.bold())
                Text(feature.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
        .frame(width: 200)
        .accessibilityElement(children: .combine)
    }

    private var purchaseBar: some View {
        VStack(spacing: 10) {
            Button(action: buy) {
                Group {
                    if isWorking {
                        ProgressView().tint(.white)
                    } else {
                        Text(store.product.map { "Unlock Pro · \($0.displayPrice)" } ?? "Unlock Pro")
                    }
                }
                .font(.title3.bold())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(.red, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(store.product == nil || isWorking)
            .opacity(store.product == nil ? 0.5 : 1)

            HStack {
                Text("One purchase, iPhone and Apple Watch")
                    .foregroundStyle(.secondary)
                Spacer()
                restoreButton
            }
            .font(.footnote)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var restoreButton: some View {
        Button("Restore Purchases") {
            Task {
                isWorking = true
                await store.restore()
                isWorking = false
            }
        }
        .font(.footnote)
        .disabled(isWorking)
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
