import SwiftUI
import MessageStore

/// List of known peers and their connection status.
struct PeersView: View {
    @ObservedObject var viewModel: MeshViewModel

    var body: some View {
        List {
            Section {
                if viewModel.peers.isEmpty {
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            Image(systemName: "person.2.slash")
                                .font(.largeTitle)
                                .foregroundColor(.secondary)
                            Text("No peers discovered yet")
                                .foregroundColor(.secondary)
                            Text("Make sure other devices are running the app nearby")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 30)
                        Spacer()
                    }
                } else {
                    ForEach(viewModel.peers) { peer in
                        HStack {
                            Circle()
                                .fill(peer.isConnected ? Color.green : Color.gray)
                                .frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(peer.nickname)
                                    .fontWeight(.medium)
                                Text("Last seen: \(peer.lastSeen, style: .relative) ago")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if peer.isConnected {
                                Text("Connected")
                                    .font(.caption)
                                    .foregroundColor(.green)
                            }
                        }
                    }
                }
            } header: {
                Text("Nearby Peers (\(viewModel.peers.filter(\.isConnected).count) connected)")
            }
        }
        .navigationTitle("Peers")
    }
}
