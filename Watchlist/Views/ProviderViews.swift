import SwiftUI
import AVKit
import Observation

private let appBackground = Color(red: 0.08, green: 0.09, blue: 0.11)

struct RootView: View {
    @State private var store = CatalogStore()

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Inicio", systemImage: "house.fill") }
            CatalogTab(title: "Series", kind: .series, store: store)
                .tabItem { Label("Series", systemImage: "tv.fill") }
            CatalogTab(title: "Películas", kind: .movie, store: store)
                .tabItem { Label("Películas", systemImage: "film.fill") }
            CatalogTab(title: "En vivo", kind: .live, store: store)
                .tabItem { Label("En vivo", systemImage: "dot.radiowaves.left.and.right") }
            SettingsView(isTab: true)
                .tabItem { Label("Ajustes", systemImage: "gearshape.fill") }
        }
        .tint(.red)
        .preferredColorScheme(.dark)
    }
}

// Un mismo título reunido desde todas las fuentes.
struct UnifiedTitle: Identifiable {
    let id: String
    let title: String
    let kind: ProviderMediaKind
    var poster: URL?
    var sources: [(item: ProviderMediaItem, connection: ProviderConnection)]
}

private func normalized(_ text: String) -> String {
    text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        .filter { $0.isLetter || $0.isNumber }
}

@Observable
@MainActor
final class CatalogStore {
    private(set) var titles: [UnifiedTitle] = []
    private(set) var isLoading = false
    private(set) var failed: [String] = []
    private(set) var hasSources = false
    private var signature = ""

    func load(force: Bool = false) async {
        let connections = ProviderConnectionStore.load()
        hasSources = !connections.isEmpty
        let current = connections.map { $0.id.uuidString }.joined()
        guard !isLoading, force || current != signature else { return }
        isLoading = true
        failed = []
        var merged: [String: UnifiedTitle] = [:]
        for connection in connections {
            do {
                for item in try await ProviderCatalogService.loadCatalog(for: connection) {
                    let key = "\(item.kind.rawValue)|\(normalized(item.title))"
                    var entry = merged[key] ?? UnifiedTitle(id: key, title: item.title, kind: item.kind, poster: nil, sources: [])
                    entry.poster = entry.poster ?? item.posterURL
                    entry.sources.append((item, connection))
                    merged[key] = entry
                }
                titles = merged.values.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            } catch {
                failed.append(connection.name)
            }
        }
        titles = merged.values.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        signature = current
        isLoading = false
    }
}

struct CatalogTab: View {
    let title: String
    let kind: ProviderMediaKind
    let store: CatalogStore
    @State private var search = ""

    private var results: [UnifiedTitle] {
        store.titles.filter { $0.kind == kind && (search.isEmpty || $0.title.localizedStandardContains(search)) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if !store.failed.isEmpty {
                    Text("No cargaron: \(store.failed.joined(separator: ", "))")
                        .font(.caption).foregroundStyle(.orange).padding(.horizontal)
                }
                if store.isLoading {
                    ProgressView("Cargando…").padding()
                }
                if results.isEmpty && !store.isLoading {
                    ContentUnavailableView(
                        store.hasSources ? "Sin resultados" : "Añade una fuente",
                        systemImage: "tv",
                        description: Text(store.hasSources ? "Tus fuentes no tienen contenido aquí." : "Ve a Ajustes y añade una lista M3U, un enlace M3U8 o Xtream.")
                    )
                    .padding(.top, 80)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 18) {
                    ForEach(results) { entry in
                        NavigationLink {
                            destination(entry)
                        } label: {
                            PosterTile(entry: entry)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .background(appBackground.ignoresSafeArea())
            .navigationTitle(title)
            .searchable(text: $search, prompt: "Buscar")
            .refreshable { await store.load(force: true) }
            .task { await store.load() }
        }
    }

    @ViewBuilder
    private func destination(_ entry: UnifiedTitle) -> some View {
        if entry.kind == .series {
            UnifiedSeriesView(entry: entry)
        } else {
            ProviderPlayerView(title: entry.title, subtitle: entry.sources.first?.item.subtitle ?? "",
                               urls: entry.sources.compactMap { $0.item.streamURL }, playbackID: entry.id)
        }
    }
}

private struct PosterTile: View {
    let entry: UnifiedTitle

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.white.opacity(0.07)
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay {
                    AsyncImage(url: entry.poster) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: "play.tv").font(.title).foregroundStyle(.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
            Text(entry.title).font(.caption.bold()).lineLimit(2, reservesSpace: true)
            if entry.sources.count > 1 {
                Text("\(entry.sources.count) fuentes").font(.caption2).foregroundStyle(.red)
            }
        }
    }
}

private struct UnifiedEpisode: Identifiable {
    let id: String
    let season: Int
    let number: Int
    let title: String
    var urls: [URL]
}

struct UnifiedSeriesView: View {
    let entry: UnifiedTitle
    @State private var episodes: [UnifiedEpisode] = []
    @State private var isLoading = true

    var body: some View {
        List {
            ForEach(Array(Set(episodes.map(\.season))).sorted(), id: \.self) { season in
                Section(season > 0 ? "Temporada \(season)" : "Episodios") {
                    ForEach(episodes.filter { $0.season == season }) { episode in
                        NavigationLink {
                            ProviderPlayerView(title: entry.title, subtitle: episode.title,
                                               urls: episode.urls, playbackID: "\(entry.id)|\(episode.id)")
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(episode.number > 0 ? "Episodio \(episode.number)" : episode.title).font(.headline)
                                Text(episode.urls.count > 1 ? "\(episode.urls.count) fuentes" : episode.title)
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if isLoading {
                ProgressView("Cargando episodios…")
            } else if episodes.isEmpty {
                ContentUnavailableView("Sin episodios", systemImage: "tv")
            }
        }
        .navigationTitle(entry.title)
        .task { await load() }
    }

    @MainActor
    private func load() async {
        var merged: [String: UnifiedEpisode] = [:]
        for source in entry.sources {
            let list = (try? await ProviderCatalogService.loadSeriesEpisodes(for: source.item, connection: source.connection)) ?? []
            for item in list {
                guard let url = item.streamURL else { continue }
                // El subtítulo tiene la forma "Temporada X · Episodio Y".
                let numbers = item.subtitle.split { !$0.isNumber }.compactMap { Int($0) }
                let season = numbers.count > 1 ? numbers[0] : 0
                let number = numbers.last ?? 0
                let key = number > 0 ? "\(season)x\(number)" : normalized(item.title)
                var episode = merged[key] ?? UnifiedEpisode(id: key, season: season, number: number, title: item.title, urls: [])
                if !episode.urls.contains(url) { episode.urls.append(url) }
                merged[key] = episode
            }
        }
        episodes = merged.values.sorted { ($0.season, $0.number, $0.title) < ($1.season, $1.number, $1.title) }
        isLoading = false
    }
}

struct ProviderPlayerView: View {
    let title: String
    let subtitle: String
    let urls: [URL]
    let playbackID: String

    @State private var sourceIndex = 0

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

            if urls.count > 1 {
                Text("Usando la fuente \(sourceIndex + 1) de \(urls.count)")
                    .font(.caption.bold())
                    .foregroundStyle(.red)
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

    // Prueba cada fuente en orden hasta que una funcione.
    @MainActor
    private func preparePlayer() async {
        loadError = nil
        let saved = UserDefaults.standard.double(forKey: progressKey)
        var index = sourceIndex
        while index < urls.count {
            let asset = AVURLAsset(url: urls[index])
            let item = AVPlayerItem(asset: asset)
            let newPlayer = AVPlayer(playerItem: item)
            playerItem = item
            player = newPlayer
            sourceIndex = index
            for _ in 0..<30 where item.status == .unknown {
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
            }
            if item.status == .readyToPlay {
                if saved > 0 {
                    await newPlayer.seek(to: CMTime(seconds: saved, preferredTimescale: 600))
                }
                newPlayer.play()
                await loadTracks(asset: asset, item: item)
                return
            }
            index += 1
        }
        player = nil
        loadError = "Ninguna de tus fuentes pudo reproducir este video."
    }

    @MainActor
    private func loadTracks(asset: AVURLAsset, item: AVPlayerItem) async {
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
