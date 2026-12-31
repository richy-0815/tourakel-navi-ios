import TourakelNaviKit
import SwiftUI

struct SettingsView: View {
    @Binding var simulate: Bool

    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss

    @State private var server = ""
    @State private var serverInvalid = false
    @State private var user = ""
    @State private var password = ""
    @State private var vehicle = Vehicle()
    @State private var fuelLabel = AppSettings.fuelLabel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://tourakel.example.org", text: $server)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Label("Server", systemImage: "server.rack")
                } footer: {
                    if serverInvalid {
                        Text("Bitte eine Adresse mit https eintragen, z. B. https://tourakel.example.org.").foregroundColor(.red)
                    } else {
                        Text("Adresse deines Tourakel-Servers, wie im Browser.")
                    }
                }

                Section {
                    TextField("Benutzer", text: $user)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passwort", text: $password)
                        .textContentType(.password)
                } header: {
                    Label("Login Tourakel", systemImage: "person.crop.circle")
                } footer: {
                    Text("Gleicher Login wie im Browser auf deinem Tourakel.")
                }

                Section {
                    number("Höhe", value: $vehicle.height, unit: "m")
                    number("Breite", value: $vehicle.width, unit: "m")
                    number("Länge", value: $vehicle.length, unit: "m")
                    number("Gewicht", value: $vehicle.weight, unit: "t")
                    number("Achslast", value: $vehicle.axle, unit: "t")
                    Stepper("Höchstgeschwindigkeit: \(vehicle.vmax) km/h", value: $vehicle.vmax, in: 60 ... 160, step: 5)
                    Toggle("Gespann (mit Anhänger)", isOn: $vehicle.trailer)
                    if vehicle.trailer {
                        Toggle("Tempo-100-Zulassung", isOn: $vehicle.tempo100)
                    }
                    Toggle("Autobahn meiden", isOn: $vehicle.avoidMotorway)
                    Toggle("Maut meiden", isOn: $vehicle.avoidToll)
                    Toggle("Fähren meiden", isOn: $vehicle.avoidFerry)
                    LabeledContent("Kraftstoff", value: fuelLabel)
                } header: {
                    Label("Fahrzeug", systemImage: "box.truck")
                } footer: {
                    Text("Den Kraftstoff stellst du im Fahrzeugprofil von Tourakel ein. Danach richten sich die Preise der Tankstellen.")
                }

                Section {
                    Picker("Nachtmodus", selection: $settings.nightMode) {
                        Text("Automatisch").tag("auto")
                        Text("Hell").tag("hell")
                        Text("Dunkel").tag("dunkel")
                    }
                } header: {
                    Label("Anzeige", systemImage: "moon.circle")
                }

                Section {
                    Toggle("Simulation (ohne Fahren testen)", isOn: $simulate)
                } footer: {
                    Text("Startet in Berlin bzw. am letzten GPS-Standort und fährt die Route ab.")
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        guard let address = ServerAddress.normalize(server) else {
                            serverInvalid = true
                            return
                        }
                        settings.serverAddress = address
                        settings.login = Login(user: user, password: password)
                        settings.vehicle = vehicle
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear {
                server = settings.serverAddress
                user = settings.login.user
                password = settings.login.password
                vehicle = settings.vehicle
            }
            .task {
                await Api.refreshFuel()
                fuelLabel = AppSettings.fuelLabel
            }
        }
    }

    private func number(_ label: String, value: Binding<Double>, unit: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField(label, value: value, format: .number.precision(.fractionLength(0 ... 2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
            Text(unit).foregroundColor(.secondary)
        }
    }
}
