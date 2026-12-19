import SwiftUI

/// Types the car number, 1 to 99; watchOS has no number pad of its own.
/// Nothing changes until Done, and an empty field means no number.
struct NumberKeypad: View {
    @Binding var number: Int?
    @Environment(\.dismiss) private var dismiss
    @State private var typed: String
    /// The first digit replaces the number the car already has.
    @State private var startsOver = true

    init(number: Binding<Int?>) {
        _number = number
        _typed = State(initialValue: number.wrappedValue.map(String.init) ?? "")
    }

    var body: some View {
        NavigationStack {
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach([1, 4, 7], id: \.self) { first in
                    GridRow {
                        ForEach(first..<first + 3, id: \.self) { digitKey($0) }
                    }
                }
                GridRow {
                    key(Image(systemName: "delete.left")) {
                        startsOver = false
                        typed = String(typed.dropLast())
                    }
                    .accessibilityLabel("Delete")
                    digitKey(0)
                    key(Image(systemName: "checkmark"), fill: .red) {
                        number = Int(typed)
                        dismiss()
                    }
                    .accessibilityLabel("Done")
                }
            }
            // Clear of the display's round corners.
            .padding(.bottom, 10)
            .ignoresSafeArea(edges: .bottom)
            .padding(.horizontal, 4)
            .navigationTitle(typed.isEmpty ? "None" : typed)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func digitKey(_ digit: Int) -> some View {
        key(Text("\(digit)")) {
            let start = startsOver || typed.count == 2 ? "" : typed
            startsOver = false
            // No leading zero, so 0 alone never becomes a number.
            typed = start.isEmpty && digit == 0 ? "" : start + "\(digit)"
        }
    }

    private func key(_ label: some View, fill: Color = Color(white: 0.2), action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(fill, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}
