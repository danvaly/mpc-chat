import SwiftUI

/// First-run onboarding that explains how to use mesh chat in Airplane Mode.
struct OnboardingView: View {
    @Binding var hasCompletedOnboarding: Bool
    @ObservedObject var viewModel: MeshViewModel
    @State private var nickname: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                // App icon area
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 60))
                    .foregroundColor(.blue)

                Text("Mesh Chat")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                Text("Offline nearby chat — no internet required")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Spacer()

                // Steps
                VStack(alignment: .leading, spacing: 16) {
                    OnboardingStep(
                        number: 1,
                        icon: "airplane",
                        title: "Enable Airplane Mode",
                        detail: "Open Settings and toggle Airplane Mode on."
                    )
                    OnboardingStep(
                        number: 2,
                        icon: "wave.3.right",
                        title: "Turn Bluetooth ON",
                        detail: "In Settings > Bluetooth, toggle it back on."
                    )
                    OnboardingStep(
                        number: 3,
                        icon: "wifi",
                        title: "Turn Wi-Fi ON (recommended)",
                        detail: "In Settings > Wi-Fi, toggle it on for better range."
                    )
                }
                .padding(.horizontal)

                Spacer()

                // Nickname
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your nickname")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("Enter nickname", text: $nickname)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal)

                // Continue button
                Button {
                    if !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        viewModel.nickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    hasCompletedOnboarding = true
                } label: {
                    Text("Get Started")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .cornerRadius(14)
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
        }
        .onAppear {
            nickname = viewModel.nickname
        }
    }
}

struct OnboardingStep: View {
    let number: Int
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .foregroundColor(.blue)
                    .font(.body)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Step \(number): \(title)")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}
