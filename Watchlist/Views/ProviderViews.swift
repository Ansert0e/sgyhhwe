import SwiftUI
import AVKit

struct ProviderCatalogView: View {
    @State private var connections = ProviderConnectionStore.load()
    @State private var selectedProviderID: UUID?
    @State private var selectedKind: ProviderMediaKind = .all
    @State private var items: [ProviderMediaItem] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var selectedConnection: ProviderConnection? {
        connections.first { $0.id == selectedProviderID }
    }

    private var visibleItems: [ProviderMediaItem] {
        selectedKind == .all ? items : items.filter { $0.kind == selectedKind }
    }

    var body: some View {
        VStack(spacing: 0) {
            if connections.isEmpty {
                ContentUnavailableView(
                    "Añade un proveedor",
                    systemImage: "tv.badge.plus",
                    description: Text("En Ajustes puedes guardar una lista M3U o una conexión Xtream Codes.")
                )
            } else {
                providerPicker
                Picker("Contenido", selection: $selectedKind) {
                    ForEach(ProviderMediaKind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 10)

                if isLoading {
                    ProgressView("Cargando catálogo…")
                        .tint(.red)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    ContentUnavailableView(
                        "No se pudo cargar",
                        systemImage: "wifi.exclamationmark",
                        description: Text(errorMessage)
                    )
                } else if visibleItems.isEmpty {
                    ContentUnavailableView(
                        "No hay contenido",
                        systemImage: "rectangle.stack",
                        description: Text("Este proveedor no devolvió elementos para esta categoría.")
                    )
                } else {
                    List(visibleItems) { item in
                        if let connection = selectedConnection {
                            if item.kind == .series {
                                NavigationLink {
                                    ProviderSeriesEpisodesView(item: item, connection: connection)
                                } label: {
                                    ProviderCatalogRow(item: item)
                                }
                            } else if let streamURL = item.streamURL {
                                NavigationLink {
                                    ProviderPlayerView(title: item.title, subtitle: item.subtitle, url: streamURL, playbackID: item.id)
                                } label: {
                                    ProviderCatalogRow(item: item)
                                }
                            } else {
                                ProviderCatalogRow(item: item)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
        }
        .background(Color(red: 0.13, green: 0.14, blue: 0.16).ignoresSafeArea())
        .navigationTitle("Proveedores")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if selectedProviderID == nil { selectedProviderID = connections.first?.id }
            await reloadCatalog()
        }
        .onChange(of: selectedProviderID) { _, _ in
            Task { await reloadCatalog() }
        }
    }

    private var providerPicker: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("FUENTE")
                .font(.caption2.bold())
                .tracking(1.2)
                .foregroundStyle(.secondary)
            Picker("Proveedor", selection: $selectedProviderID) {
                ForEach(connections) { connection in
                    Text(connection.name).tag(Optional(connection.id))
                }
            }
            .pickerStyle(.menu)
            .tint(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.top, 12)
    }

    @MainActor
    private func reloadCatalog() async {
        guard let connection = selectedConnection else { items = []; return }
        isLoading = true
        errorMessage = nil
        do {
            items = try await ProviderCatalogService.loadCatalog(for: connection)
        } catch {
            items = []
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

private struct ProviderCatalogRow: View {
    let item: ProviderMediaItem

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: item.posterURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.white.opacity(0.08))
                        .overlay(Image(systemName: iconName).foregroundStyle(.secondary))
                }
            }
            .frame(width: 62, height: 86)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Text(item.kind.rawValue.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.red)
            }
            Spacer(minLength: 0)
            Image(systemName: item.kind == .series ? "chevron.right" : "play.fill")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 5)
        .listRowBackground(Color.clear)
    }

    private var iconName: String {
        switch item.kind {
        case .live: return "dot.radiowaves.left.and.right"
        case .movie: return "film"
        case .series: return "tv"
        case .episode: return "play.rectangle"
        case .all: return "play"
        }
    }
}

struct ProviderSeriesEpisodesView: View {
    let item: ProviderMediaItem
    let connection: ProviderConnection
    @State private var episodes: [ProviderMediaItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Cargando episodios…").tint(.red)
            } else if let errorMessage {
                ContentUnavailableView("No se pudieron cargar los episodios", systemImage: "wifi.exclamationmark", description: Text(errorMessage))
            } else if episodes.isEmpty {
                ContentUnavailableView("Sin episodios", systemImage: "tv", description: Text("El proveedor no devolvió episodios para esta serie."))
            } else {
                List(episodes) { episode in
                    if let url = episode.streamURL {
                        NavigationLink {
                            ProviderPlayerView(title: episode.title, subtitle: episode.subtitle, url: url, playbackID: episode.id)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "play.rectangle.fill")
                                    .font(.title2)
                                    .foregroundStyle(.red)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(episode.title).font(.subheadline.bold())
                                    Text(episode.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .background(Color(red: 0.13, green: 0.14, blue: 0.16).ignoresSafeArea())
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                episodes = try await ProviderCatalogService.loadSeriesEpisodes(for: item, connection: connection)
            } catch {
                errorMessage = error.localizedDescription
            }
            isLoading = false
        }
    }
}

struct ProviderPlayerView: View {
    let title: String
    let subtitle: String
    let url: URL
    let playbackID: String

    @State private var player: AVPlayer?
    @State private var playerItem: AVPlayerItem?
    @State private var audioGroup: AVMediaSelectionGroup?
    @State private var subtitleGroup: AVMediaSelectionGroup?
    @State private var audioOptions: [AVMediaSelectionOption] = []
    @State private var subtitleOptions: [AVMediaSelectionOption] = []
    @State private var selectedAudioName = "Automático"
    @State private var selectedSubtitleName = "Desactivados"
    @State private var loadError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let player {
                VideoPlayer(player: player)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else if let loadError {
                ContentUnavailableView("No se pudo reproducir", systemImage: "play.slash", description: Text(loadError))
            } else {
                ProgressView("Preparando reproducción…")
                    .tint(.red)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 9, contentMode: .fit)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title2.bold())
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Menu {
                    if audioOptions.isEmpty {
                        Text("El stream no ofrece pistas de audio seleccionables")
                    } else {
                        ForEach(audioOptions.indices, id: \.self) { index in
                            let option = audioOptions[index]
                            Button(option.displayName) {
                                if let audioGroup { playerItem?.select(option, in: audioGroup) }
                                selectedAudioName = option.displayName
                            }
                        }
                    }
                } label: {
                    Label("Audio", systemImage: "speaker.wave.2")
                        .font(.caption.bold())
                        .padding(10)
                        .background(.white.opacity(0.08), in: Capsule())
                }

                Menu {
                    Button("Desactivados") {
                        if let subtitleGroup { playerItem?.select(nil, in: subtitleGroup) }
                        selectedSubtitleName = "Desactivados"
                    }
                    ForEach(subtitleOptions.indices, id: \.self) { index in
                        let option = subtitleOptions[index]
                        Button(option.displayName) {
                            if let subtitleGroup { playerItem?.select(option, in: subtitleGroup) }
                            selectedSubtitleName = option.displayName
                        }
                    }
                } label: {
                    Label("Subtítulos", systemImage: "captions.bubble")
                        .font(.caption.bold())
                        .padding(10)
                        .background(.white.opacity(0.08), in: Capsule())
                }

                Spacer(minLength: 0)
                Label("Calidad automática", systemImage: "sparkles")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Text("El audio, los subtítulos y la calidad dependen de las pistas y variantes que entregue el proveedor. En HLS, el reproductor ajusta la calidad automáticamente.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color(red: 0.08, green: 0.09, blue: 0.11).ignoresSafeArea())
        .navigationTitle("Reproductor")
        .navigationBarTitleDisplayMode(.inline)
        .task { await preparePlayer() }
        .onDisappear { savePlaybackPosition() }
    }

    @MainActor
    private func preparePlayer() async {
        guard player == nil else { return }
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        playerItem = item
        let newPlayer = AVPlayer(playerItem: item)
        player = newPlayer

        let savedSeconds = UserDefaults.standard.double(forKey: progressKey)
        if savedSeconds > 0 {
            let time = CMTime(seconds: savedSeconds, preferredTimescale: 600)
            await newPlayer.seek(to: time)
        }
        newPlayer.play()

        do {
            audioGroup = try await asset.loadMediaSelectionGroup(for: .audible)
            subtitleGroup = try await asset.loadMediaSelectionGroup(for: .legible)
            audioOptions = audioGroup?.options ?? []
            subtitleOptions = subtitleGroup?.options ?? []
            if let audioGroup, let selected = item.currentMediaSelection.selectedMediaOption(in: audioGroup) {
                selectedAudioName = selected.displayName
            }
            if let subtitleGroup, let selected = item.currentMediaSelection.selectedMediaOption(in: subtitleGroup) {
                selectedSubtitleName = selected.displayName
            }
        } catch {
            // Some streams do not expose selectable media tracks; playback can continue.
        }
    }

    private var progressKey: String { "watchlist.provider.position.\(playbackID)" }

    private func savePlaybackPosition() {
        guard let player else { return }
        let seconds = player.currentTime().seconds
        if seconds.isFinite && seconds > 0 {
            UserDefaults.standard.set(seconds, forKey: progressKey)
        }
        player.pause()
    }
}
