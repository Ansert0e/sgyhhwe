
import SwiftUI
import Security

// MARK: - Provider model

struct ProviderConnection: Identifiable, Codable {
    var id = UUID()
    var name: String
    var type: String
    var url: String
    var username: String
    var password: String
}

// MARK: - Secure storage

enum ProviderConnectionStore {
    private static let key = "watchlist_provider_connections"

    static func load() -> [ProviderConnection] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: key,
            kSecAttrAccount as String: "providers",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        // Copia local: se usa si el llavero falla (apps firmadas por fuera).
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([ProviderConnection].self, from: data) {
            return saved
        }

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let connections = try? JSONDecoder().decode(
                [ProviderConnection].self,
                from: data
              ) else {
            return []
        }

        return connections
    }

    static func save(_ connections: [ProviderConnection]) -> Bool {
        guard let data = try? JSONEncoder().encode(connections) else {
            return false
        }

        if saveToKeychain(data) {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(data, forKey: key)
        }
        return true
    }

    private static func saveToKeychain(_ data: Data) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: key,
            kSecAttrAccount as String: "providers"
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let status = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )

        if status == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            newItem[kSecAttrAccessible as String] =
                kSecAttrAccessibleWhenUnlockedThisDeviceOnly

            return SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess
        }

        return status == errSecSuccess
    }
}

// MARK: - Settings

struct SettingsView: View {
    var isTab = false
    @Environment(\.dismiss) private var dismiss
    @Environment(AppAppearanceSettings.self) private var appearance

    @State private var apiKey =
        UserDefaults.standard.string(forKey: "tmdb_api_key") ?? ""

    @State private var selectedFontSize: AppFontSize = {
        let saved = UserDefaults.standard.string(forKey: "watchlist_font_size")
        return AppFontSize(rawValue: saved ?? "") ?? .normal
    }()

    @State private var showKey = false
    @State private var showingAddProvider = false
    @State private var connections = ProviderConnectionStore.load()
    @State private var showingStorageError = false

    var body: some View {
        NavigationStack {
            Form {

                // MARK: Appearance

                Section {
                    Picker("Tamaño de letra", selection: $selectedFontSize) {
                        ForEach(AppFontSize.allCases) { size in
                            Text(size.rawValue)
                                .tag(size)
                        }
                    }
                    .onChange(of: selectedFontSize) { _, newValue in
                        appearance.fontSize = newValue
                        UserDefaults.standard.set(
                            newValue.rawValue,
                            forKey: "watchlist_font_size"
                        )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Vista previa")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("Tu universo de series")
                            .font(
                                .system(
                                    size: 20 * selectedFontSize.scale,
                                    weight: .bold
                                )
                            )
                            .minimumScaleFactor(0.7)
                            .lineLimit(2)

                        Text("Así se verá el texto en Watchlist.")
                            .font(
                                .system(
                                    size: 14 * selectedFontSize.scale
                                )
                            )
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)

                } header: {
                    Text("Apariencia")
                } footer: {
                    Text("El tamaño seleccionado se guarda automáticamente.")
                }

                // MARK: TMDB

                Section("Conexión con TMDB") {
                    HStack {
                        Group {
                            if showKey {
                                TextField("API Key", text: $apiKey)
                            } else {
                                SecureField("API Key", text: $apiKey)
                            }
                        }

                        Button {
                            showKey.toggle()
                        } label: {
                            Image(systemName: showKey ? "eye.slash" : "eye")
                        }
                    }

                    if let tmdbSettingsURL = URL(string: "https://www.themoviedb.org/settings/api") {
                        Link("Solicitar una clave gratuita en TMDB", destination: tmdbSettingsURL)
                    }

                    Text("La clave se guarda únicamente en este iPhone.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // MARK: Providers

                Section {
                    if connections.isEmpty {
                        ContentUnavailableView(
                            "Sin proveedores",
                            systemImage: "tv",
                            description: Text(
                                "Añade una conexión para cargar su catálogo y reproducir contenido compatible."
                            )
                        )
                        .listRowBackground(Color.clear)

                    } else {
                        ForEach(connections) { connection in
                            HStack(spacing: 12) {
                                Image(systemName: "play.rectangle.fill")
                                    .font(.title2)
                                    .foregroundStyle(.red)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(connection.name)
                                        .font(.headline)

                                    Text(connection.type)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button(role: .destructive) {
                                    removeConnection(connection)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    Button {
                        showingAddProvider = true
                    } label: {
                        Label(
                            "Añadir proveedor",
                            systemImage: "plus.circle.fill"
                        )
                    }

                } header: {
                    Text("Mis conexiones IPTV")
                } footer: {
                    Text(
                        "Puedes conectar varios proveedores compatibles. El catálogo y el reproductor integrado admiten streams estándar; el contenido disponible depende de cada proveedor."
                    )
                }

                // MARK: About

                Section("Acerca de") {
                    LabeledContent("Aplicación", value: "Watchlist")
                    LabeledContent("Versión", value: "1.0")

                    Text("Los datos de seguimiento se almacenan localmente.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // MARK: Save

                Section {
                    Button("Guardar configuración") {
                        UserDefaults.standard.set(
                            apiKey.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            ),
                            forKey: "tmdb_api_key"
                        )

                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.13, green: 0.14, blue: 0.16))
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !isTab {
                        Button("Cerrar") {
                            dismiss()
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAddProvider) {
                AddProviderView { connection in
                    connections.append(connection)

                    if !ProviderConnectionStore.save(connections) {
                        connections.removeLast()
                        showingStorageError = true
                    }
                }
            }
            .alert("No se pudo guardar", isPresented: $showingStorageError) {
                Button("Aceptar", role: .cancel) {}
            } message: {
                Text("No se pudo guardar la conexión en el llavero del iPhone.")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func removeConnection(_ connection: ProviderConnection) {
        let previous = connections
        connections.removeAll { $0.id == connection.id }

        if !ProviderConnectionStore.save(connections) {
            connections = previous
            showingStorageError = true
        }
    }
}

// MARK: - Add provider

struct AddProviderView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var type = "M3U"
    @State private var url = ""
    @State private var username = ""
    @State private var password = ""

    var onSave: (ProviderConnection) -> Void

    private var normalizedURL: String {
        let text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || text.contains("://") ? text : "http://" + text
    }

    private var validURL: Bool {
        guard let parsed = URL(string: normalizedURL),
              parsed.host != nil,
              let scheme = parsed.scheme?.lowercased() else {
            return false
        }

        return scheme == "https" || scheme == "http"
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        validURL &&
        (type == "M3U" || (!username.isEmpty && !password.isEmpty))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Información") {
                    TextField("Nombre del proveedor", text: $name)

                    Picker("Tipo de conexión", selection: $type) {
                        Text("M3U").tag("M3U")
                        Text("Xtream Codes").tag("Xtream Codes")
                    }
                }

                Section(type == "M3U" ? "Lista M3U" : "Servidor") {
                    TextField(
                        type == "M3U" ? "URL de la lista M3U" : "URL del servidor",
                        text: $url
                    )
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                }

                if type == "Xtream Codes" {
                    Section("Credenciales") {
                        TextField("Usuario", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        SecureField("Contraseña", text: $password)
                    }
                }

                Section {
                    Text(
                        "La conexión debe ser proporcionada por un servicio "
                        + "compatible y autorizado."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Nuevo proveedor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        let connection = ProviderConnection(
                            name: name.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            ),
                            type: type,
                            url: normalizedURL,
                            username: username,
                            password: password
                        )

                        onSave(connection)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
