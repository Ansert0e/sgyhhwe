import Foundation
import Combine
import SwiftData

@MainActor
final class TMDBService: ObservableObject {
    static let shared = TMDBService()
    @Published var isLoading = false
    @Published var errorMessage: String?
    private let baseURL = URL(string: "https://api.themoviedb.org/3")
    private let imageBase = "https://image.tmdb.org/t/p/w500"
    private init() {}

    var apiKey: String { UserDefaults.standard.string(forKey: "tmdb_api_key") ?? "" }
    var hasAPIKey: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    func imageURL(_ path: String?) -> URL? { guard let path else { return nil }; return URL(string: imageBase + path) }

    private func request<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        guard hasAPIKey else { throw TMDBError.missingKey }
        guard let baseURL,
              var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false) else {
            throw TMDBError.requestFailed
        }
        components.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "language", value: "es-ES")
        ] + query
        guard let requestURL = components.url else { throw TMDBError.requestFailed }
        var req = URLRequest(url: requestURL)
        req.timeoutInterval = 25
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw TMDBError.requestFailed }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func searchSeries(_ term: String) async throws -> [TMDBSeriesResult] {
        let response: TMDBSearchResponse = try await request("search/tv", query: [URLQueryItem(name: "query", value: term), URLQueryItem(name: "include_adult", value: "false")])
        return response.results
    }

    func importSeries(_ result: TMDBSeriesResult, into context: ModelContext) async throws {
        let details: TMDBSeriesDetails = try await request("tv/\(result.id)")
        let series = TVSeries(id: details.id, name: details.name, overview: details.overview, posterPath: details.poster_path, backdropPath: details.backdrop_path, firstAirDate: details.first_air_date ?? "", status: details.status ?? "")
        context.insert(series)
        for season in details.seasons where season.season_number > 0 {
            let seasonDetails: TMDBSeasonDetails = try await request("tv/\(details.id)/season/\(season.season_number)")
            for item in seasonDetails.episodes {
                let episode = Episode(seriesID: details.id, seasonNumber: item.season_number, episodeNumber: item.episode_number, name: item.name ?? "Episodio \(item.episode_number)", overview: item.overview ?? "", runtime: item.runtime, stillPath: item.still_path)
                episode.series = series
            }
        }
        try context.save()
    }
}

enum TMDBError: LocalizedError {
    case missingKey, requestFailed
    var errorDescription: String? {
        switch self { case .missingKey: return "Añade tu clave API de TMDB en Ajustes."; case .requestFailed: return "No se pudo consultar TMDB. Revisa tu conexión o tu clave API." }
    }
}
