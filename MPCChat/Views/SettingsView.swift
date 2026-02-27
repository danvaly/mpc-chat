import SwiftUI

/// Settings screen for nickname and mesh configuration.
struct SettingsView: View {
    @ObservedObject var viewModel: MeshViewModel
    @State private var editedNickname: String = ""

    var body: some View {
        Form {
            Section("Profile") {
                HStack {
                    Text("Nickname")
                    Spacer()
                    TextField("Nickname", text: $editedNickname)
                        .multilineTextAlignment(.trailing)
                        .autocorrectionDisabled()
                        .onSubmit {
                            let trimmed = editedNickname.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                viewModel.nickname = trimmed
                            }
                        }
                }
            }

            Section("Mesh Network") {
                HStack {
                    Text("Status")
                    Spacer()
                    Text(viewModel.isRunning ? "Active" : "Inactive")
                        .foregroundColor(viewModel.isRunning ? .green : .secondary)
                }
                HStack {
                    Text("Connected Peers")
                    Spacer()
                    Text("\(viewModel.connectedCount)")
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("Room")
                    Spacer()
                    Text("#\(viewModel.currentRoom)")
                        .foregroundColor(.secondary)
                }
            }

            Section("About") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("1.0.0")
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("Protocol")
                    Spacer()
                    Text("v1 (JSON)")
                        .foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Settings")
        .onAppear {
            editedNickname = viewModel.nickname
        }
    }
}
