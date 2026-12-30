import Foundation
import SwiftData

@Model
final class TVSeries {
    @Attribute(.unique) var id: Int
    var name: String
    var overview: String
    var posterPath: String?
    var backdropPath: String?
    var firstAirDate: String
    var status: String
    var dateAdded: Date
    var isFavorite: Bool
    @Relationship(deleteRule: .cascade, inverse: \Episode.series) var episodes: [Episode]

    init(id: Int, name: String, overview: String = "", posterPath: String? = nil, backdropPath: String? = nil, firstAirDate: String = "", status: String = "En curso", dateAdded: Date = .now, isFavorite: Bool = false, episodes: [Episode] = []) {
        self.id = id; self.name = name; self.overview = overview; self.posterPath = posterPath
        self.backdropPath = backdropPath; self.firstAirDate = firstAirDate; self.status = status
        self.dateAdded = dateAdded; self.isFavorite = isFavorite; self.episodes = episodes
    }

    var watchedCount: Int { episodes.filter { $0.isWatched }.count }
    var progress: Double { episodes.isEmpty ? 0 : Double(watchedCount) / Double(episodes.count) }
    var nextEpisode: Episode? { episodes.filter { !$0.isWatched }.sorted { ($0.seasonNumber, $0.episodeNumber) < ($1.seasonNumber, $1.episodeNumber) }.first }
}

@Model
final class Episode {
    @Attribute(.unique) var id: String
    var seasonNumber: Int
    var episodeNumber: Int
    var name: String
    var overview: String
    var runtime: Int?
    var stillPath: String?
    var isWatched: Bool
    var positionSeconds: Int
    var watchedAt: Date?
    var series: TVSeries?

    init(seriesID: Int, seasonNumber: Int, episodeNumber: Int, name: String, overview: String = "", runtime: Int? = nil, stillPath: String? = nil, isWatched: Bool = false, positionSeconds: Int = 0, watchedAt: Date? = nil) {
        self.id = "\(seriesID)-\(seasonNumber)-\(episodeNumber)"
        self.seasonNumber = seasonNumber; self.episodeNumber = episodeNumber; self.name = name
        self.overview = overview; self.runtime = runtime; self.stillPath = stillPath
        self.isWatched = isWatched; self.positionSeconds = positionSeconds; self.watchedAt = watchedAt
    }
}

struct TMDBSearchResponse: Decodable { let results: [TMDBSeriesResult] }
struct TMDBSeriesResult: Decodable, Identifiable {
    let id: Int; let name: String; let overview: String; let poster_path: String?
    let backdrop_path: String?; let first_air_date: String?
}
struct TMDBSeriesDetails: Decodable {
    let id: Int; let name: String; let overview: String; let poster_path: String?
    let backdrop_path: String?; let first_air_date: String?; let status: String?
    let seasons: [TMDBSeasonSummary]
}
struct TMDBSeasonSummary: Decodable { let season_number: Int; let episode_count: Int; let name: String }
struct TMDBSeasonDetails: Decodable { let episodes: [TMDBEpisodeResult] }
struct TMDBEpisodeResult: Decodable {
    let id: Int; let episode_number: Int; let season_number: Int; let name: String?
    let overview: String?; let runtime: Int?; let still_path: String?
}
