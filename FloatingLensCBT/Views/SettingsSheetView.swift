import SwiftUI

struct SettingsSheetView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let onApplyAndReload: () -> Void

    @State private var draftURL: String = ""
    @State private var draftUA: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Server CBT")) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Start URL")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("http://cbt.dp2jkt.com", text: $draftURL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom User-Agent")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("dp2jktsukses", text: $draftUA)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                    }
                }

                Section(header: Text("Proteksi & Tampilan")) {
                    Toggle("Anti-Blur / Visibility Spoof", isOn: $settings.antiBlurEnabled)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Transparansi Bubble")
                            Spacer()
                            Text("\(Int(settings.bubbleOpacity * 100))%")
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $settings.bubbleOpacity, in: 0.2...1.0, step: 0.05)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        settings.resetDefaults()
                        draftURL = settings.startURL
                        draftUA = settings.userAgent
                    } label: {
                        Label("Reset ke Default CBT", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("Pengaturan CBT")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        settings.startURL = draftURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        settings.userAgent = draftUA.trimmingCharacters(in: .whitespacesAndNewlines)
                        onApplyAndReload()
                        dismiss()
                    }
                    .font(.body.weight(.semibold))
                }
            }
            .onAppear {
                draftURL = settings.startURL
                draftUA = settings.userAgent
            }
        }
    }
}
