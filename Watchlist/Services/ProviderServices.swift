import Foundation

// MARK: - Provider catalog models

enum ProviderMediaKind: String, CaseIterable, Identifiable {
    case all = "Todo"
    case live = "Canales"
    case movie = "Películas"
    case series = "Series"
    case episode = "Episodios"

    var id: String { rawValue }
}

struct ProviderMediaItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let kind: ProviderMediaKind
    let streamURL: URL?
    let posterURL: URL?
    let providerName: String
    let providerSeriesID: String?
    var episodes: [ProviderMediaItem] = []
}

enum ProviderServiceError: LocalizedError {
    case invalidURL
    case network(String)
    case invalidResponse
    case emptyPlaylist
    case unsupportedProvider

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "La dirección del proveedor no es válida."
        case .network(let message): return message
        case .invalidResponse: return "El proveedor devolvió una respuesta que no se pudo leer."
        case .emptyPlaylist: return "La lista M3U no contiene elementos reproducibles."
        case .unsupportedProvider: return "Este tipo de conexión todavía no es compatible."
        }
    }
}

// MARK: - Catalog service

enum ProviderCatalogService {
    static func loadCatalog(for connection: ProviderConnection) async throws -> [ProviderMediaItem] {
        if connection.type == "M3U" {
            return try await loadM3U(connection)
        }
        if connection.type == "Xtream Codes" {
            return try await loadXtreamCatalog(connection)
        }
        throw ProviderServiceError.unsupportedProvider
    }

    static func loadSeriesEpisodes(
        for item: ProviderMediaItem,
        connection: ProviderConnection
    ) async throws -> [ProviderMediaItem] {
        if connection.type == "M3U" { return item.episodes }
        guard connection.type == "Xtream Codes",
              let seriesID = item.providerSeriesID else {
            throw ProviderServiceError.unsupportedProvider
        }

        let json = try await xtreamRequest(connection, action: "get_series_info", extra: [
            URLQueryItem(name: "series_id", value: seriesID)
        ])
        guard let root = json as? [String: Any],
              let seasons = root["episodes"] as? [String: Any] else {
            throw ProviderServiceError.invalidResponse
        }

        var result: [ProviderMediaItem] = []
        for seasonKey in seasons.keys.sorted(by: seasonSort) {
            guard let entries = seasons[seasonKey] as? [[String: Any]] else { continue }
            for entry in entries {
                guard let episodeID = stringValue(entry["id"]) else { continue }
                let episodeTitle = stringValue(entry["title"]) ?? "Episodio \(result.count + 1)"
                let episodeNumber = stringValue(entry["episode_num"]) ?? ""
                let ext = stringValue(entry["container_extension"]) ?? "mp4"
                let url = xtreamStreamURL(connection, type: "series", id: episodeID, extension: ext)
                let seasonNumber = Int(seasonKey) ?? 0
                result.append(ProviderMediaItem(
                    id: "\(seriesID)-\(episodeID)",
                    title: episodeTitle,
                    subtitle: seasonNumber > 0 ? "Temporada \(seasonNumber) · Episodio \(episodeNumber)" : "Episodio \(episodeNumber)",
                    kind: .episode,
                    streamURL: url,
                    posterURL: URL(string: stringValue((entry["info"] as? [String: Any])?["movie_image"]) ?? ""),
                    providerName: connection.name,
                    providerSeriesID: nil
                ))
            }
        }
        return result
    }

    private static func loadXtreamCatalog(_ connection: ProviderConnection) async throws -> [ProviderMediaItem] {
        var result: [ProviderMediaItem] = []

        let live = try await xtreamRequest(connection, action: "get_live_streams")
        if let rows = live as? [[String: Any]] {
            result += rows.compactMap { row in
                guard let id = stringValue(row["stream_id"]),
                      let name = stringValue(row["name"]) else { return nil }
                return ProviderMediaItem(
                    id: "live-\(id)", title: name,
                    subtitle: stringValue(row["category_name"]) ?? "Canal en vivo",
                    kind: .live,
                    streamURL: xtreamStreamURL(connection, type: "live", id: id, extension: stringValue(row["container_extension"]) ?? "m3u8"),
                    posterURL: URL(string: stringValue(row["stream_icon"]) ?? ""),
                    providerName: connection.name, providerSeriesID: nil
                )
            }
        }

        let movies = try await xtreamRequest(connection, action: "get_vod_streams")
        if let rows = movies as? [[String: Any]] {
            result += rows.compactMap { row in
                guard let id = stringValue(row["stream_id"]),
                      let name = stringValue(row["name"]) else { return nil }
                return ProviderMediaItem(
                    id: "movie-\(id)", title: name,
                    subtitle: stringValue(row["category_name"]) ?? "Película",
                    kind: .movie,
                    streamURL: xtreamStreamURL(connection, type: "movie", id: id, extension: stringValue(row["container_extension"]) ?? "mp4"),
                    posterURL: URL(string: stringValue(row["stream_icon"]) ?? ""),
                    providerName: connection.name, providerSeriesID: nil
                )
            }
        }

        let series = try await xtreamRequest(connection, action: "get_series")
        if let rows = series as? [[String: Any]] {
            result += rows.compactMap { row in
                guard let id = stringValue(row["series_id"] ?? row["id"]),
                      let name = stringValue(row["name"]) else { return nil }
                return ProviderMediaItem(
                    id: "series-\(id)", title: name,
                    subtitle: stringValue(row["category_name"]) ?? "Serie",
                    kind: .series, streamURL: nil,
                    posterURL: URL(string: stringValue(row["cover"]) ?? ""),
                    providerName: connection.name, providerSeriesID: id
                )
            }
        }

        if result.isEmpty { throw ProviderServiceError.emptyPlaylist }
        return result
    }

    private static func xtreamRequest(
        _ connection: ProviderConnection,
        action: String,
        extra: [URLQueryItem] = []
    ) async throws -> Any {
        guard var components = URLComponents(string: connection.url),
              let scheme = components.scheme,
              ["http", "https"].contains(scheme.lowercased()),
              components.host != nil else {
            throw ProviderServiceError.invalidURL
        }
        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = "/" + (basePath.isEmpty ? "" : basePath + "/") + "player_api.php"
        components.queryItems = [
            URLQueryItem(name: "username", value: connection.username),
            URLQueryItem(name: "password", value: connection.password),
            URLQueryItem(name: "action", value: action)
        ] + extra
        guard let url = components.url else { throw ProviderServiceError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 35
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                throw ProviderServiceError.network("El servidor rechazó la solicitud (respuesta HTTP no válida).")
            }
            return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch let error as ProviderServiceError {
            throw error
        } catch {
            throw ProviderServiceError.network("No se pudo conectar con el proveedor: \(error.localizedDescription)")
        }
    }

    private static func loadM3U(_ connection: ProviderConnection) async throws -> [ProviderMediaItem] {
        guard let url = URL(string: connection.url),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            throw ProviderServiceError.invalidURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 45
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let text = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .isoLatin1) else {
                throw ProviderServiceError.invalidResponse
            }
            let start = text.prefix(500).lowercased()
            if start.contains("<html") || start.contains("<!doctype") {
                throw ProviderServiceError.network("Esa dirección es una página web, no una lista M3U. Pide a tu proveedor el enlace de la lista.")
            }
            let lines = text.components(separatedBy: .newlines)
            var result: [ProviderMediaItem] = []
            var pendingTitle: String?
            var pendingLogo: URL?
            var pendingGroup = ""

            for lineValue in lines {
                let line = lineValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if line.hasPrefix("#EXTINF:") {
                    let pieces = line.components(separatedBy: ",")
                    pendingTitle = pieces.last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Canal"
                    pendingLogo = attribute("tvg-logo", in: line).flatMap(URL.init(string:))
                    pendingGroup = attribute("group-title", in: line) ?? ""
                } else if !line.isEmpty && !line.hasPrefix("#"),
                          let streamURL = URL(string: line),
                          let title = pendingTitle {
                    let lowerGroup = pendingGroup.lowercased()
                    let lowerPath = streamURL.pathExtension.lowercased()
                    let isMovie = lowerGroup.contains("movie") || lowerGroup.contains("pelicula") || lowerGroup.contains("película") || ["mp4", "mkv", "avi"].contains(lowerPath)
                    let kind: ProviderMediaKind = isMovie ? .movie : .live
                    result.append(ProviderMediaItem(
                        id: "m3u-\(line)",
                        title: title,
                        subtitle: pendingGroup.isEmpty ? (isMovie ? "Película" : "Canal") : pendingGroup,
                        kind: kind,
                        streamURL: streamURL,
                        posterURL: pendingLogo,
                        providerName: connection.name,
                        providerSeriesID: nil
                    ))
                    pendingTitle = nil
                    pendingLogo = nil
                    pendingGroup = ""
                }
            }
            // Un .m3u8 con etiquetas #EXT-X- es un video HLS, no una lista de canales.
            if text.contains("#EXT-X-") {
                let video = ProviderMediaItem(
                    id: "hls-\(connection.id.uuidString)", title: connection.name,
                    subtitle: "Video M3U8", kind: .movie, streamURL: url,
                    posterURL: nil, providerName: connection.name, providerSeriesID: nil
                )
                return groupSeries([video])
            }
            if result.isEmpty { throw ProviderServiceError.emptyPlaylist }
            return groupSeries(result)
        } catch let error as ProviderServiceError {
            throw error
        } catch {
            throw ProviderServiceError.network("No se pudo descargar la lista M3U: \(error.localizedDescription)")
        }
    }

    // Agrupa entradas como "Serie S01E02" o "Serie 1x02" en una sola serie.
    private static func groupSeries(_ items: [ProviderMediaItem]) -> [ProviderMediaItem] {
        let pattern = #"^(.*?)[\s._\-]*(?:[Ss](\d{1,2})[\s._\-]*[Ee](\d{1,4})|\b(\d{1,2})x(\d{1,4})\b)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return items }

        var others: [ProviderMediaItem] = []
        var order: [String] = []
        var groups: [String: [(season: Int, number: Int, item: ProviderMediaItem)]] = [:]

        for item in items {
            let title = item.title
            guard let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)) else {
                others.append(item)
                continue
            }
            func part(_ index: Int) -> String? {
                Range(match.range(at: index), in: title).map { String(title[$0]) }
            }
            let name = (part(1) ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty,
                  let season = Int(part(2) ?? part(4) ?? ""),
                  let number = Int(part(3) ?? part(5) ?? "") else {
                others.append(item)
                continue
            }
            if groups[name] == nil { order.append(name) }
            let episode = ProviderMediaItem(
                id: item.id, title: title,
                subtitle: "Temporada \(season) · Episodio \(number)",
                kind: .episode, streamURL: item.streamURL,
                posterURL: item.posterURL, providerName: item.providerName,
                providerSeriesID: nil
            )
            groups[name, default: []].append((season, number, episode))
        }

        let series = order.map { name -> ProviderMediaItem in
            let entries = (groups[name] ?? []).sorted { ($0.season, $0.number) < ($1.season, $1.number) }
            return ProviderMediaItem(
                id: "m3u-series-\(name)", title: name,
                subtitle: "\(entries.count) episodios",
                kind: .series, streamURL: nil,
                posterURL: entries.first?.item.posterURL,
                providerName: entries.first?.item.providerName ?? "",
                providerSeriesID: name,
                episodes: entries.map { $0.item }
            )
        }
        return series + others
    }

    private static func xtreamStreamURL(
        _ connection: ProviderConnection,
        type: String,
        id: String,
        extension fileExtension: String
    ) -> URL? {
        guard var components = URLComponents(string: connection.url),
              let host = components.host else { return nil }
        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let segmentAllowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let prefixSegments = basePath.split(separator: "/").map(String.init)
        let streamSegments = [type, connection.username, connection.password, "\(id).\(fileExtension)"]
        let segments = prefixSegments + streamSegments
        components.percentEncodedPath = "/" + segments.map { $0.addingPercentEncoding(withAllowedCharacters: segmentAllowed) ?? $0 }.joined(separator: "/")
        components.query = nil
        components.fragment = nil
        components.host = host
        return components.url
    }

    private static func attribute(_ name: String, in line: String) -> String? {
        let pattern = "\\b\(NSRegularExpression.escapedPattern(for: name))=\\\"([^\\\"]*)\\\""
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        return String(line[range])
    }

    private static func stringValue(_ value: Any?) -> String? {
        if let string = value as? String, !string.isEmpty { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private static func seasonSort(_ lhs: String, _ rhs: String) -> Bool {
        (Int(lhs) ?? Int.max) < (Int(rhs) ?? Int.max)
    }
}
