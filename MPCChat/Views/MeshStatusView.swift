import SwiftUI

/// Mesh status panel showing connectivity information and warnings.
struct MeshStatusView: View {
    @ObservedObject var viewModel: MeshViewModel

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Circle()
                    .fill(viewModel.isRunning ? Color.green : Color.red)
                    .frame(width: 10, height: 10)
                Text(viewModel.isRunning ? "Mesh Active" : "Mesh Inactive")
                    .font(.headline)
                Spacer()
                Text("Peers: \(viewModel.connectedCount)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            if viewModel.connectedCount > 0 {
                HStack {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .foregroundColor(.green)
                    Text("Connected to \(viewModel.connectedCount) peer\(viewModel.connectedCount == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }

            if viewModel.bluetoothWarning {
                WarningBanner(
                    icon: "exclamationmark.triangle",
                    text: "Bluetooth is off. Enable it for mesh networking.",
                    color: .red
                )
            }

            if viewModel.wifiWarning {
                WarningBanner(
                    icon: "wifi.slash",
                    text: "Wi-Fi is off. Performance may be reduced.",
                    color: .orange
                )
            }
        }
        .padding()
        .background(Color(.systemGroupedBackground))
        .cornerRadius(12)
    }
}

struct WarningBanner: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
            Text(text)
                .font(.caption)
                .foregroundColor(color)
            Spacer()
        }
        .padding(.vertical, 4)
    }
}
