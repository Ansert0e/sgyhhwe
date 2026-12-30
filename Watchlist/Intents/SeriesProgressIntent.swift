import AppIntents
import SwiftData

struct SeriesProgressIntent: AppIntent {
    static var title: LocalizedStringResource = "Consultar progreso de serie"
    static var description = IntentDescription(
        "Consulta el siguiente episodio pendiente de una serie."
    )

    @Parameter(title: "Nombre de la serie")
    var seriesName: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = ModelContext(WatchlistApp.sharedModelContainer)

        let descriptor = FetchDescriptor<TVSeries>()
        let allSeries = try context.fetch(descriptor)

        guard let series = allSeries.first(where: {
            $0.name.localizedCaseInsensitiveContains(seriesName)
        }) else {
            return .result(
                dialog: "No encontré esa serie en tu lista."
            )
        }

        guard let next = series.nextEpisode else {
            return .result(
                dialog: "¡Ya terminaste todos los episodios de \(series.name)!"
            )
        }

        let position = next.positionSeconds > 0
            ? " La dejaste en el minuto \(next.positionSeconds / 60) y \(next.positionSeconds % 60) segundos."
            : " Todavía no has guardado una posición para este capítulo."

        let message = """
        Vas por la temporada \(next.seasonNumber), \
        capítulo \(next.episodeNumber) de \(series.name): \
        \(next.name).\(position)
        """

        return .result(
            dialog: IntentDialog(stringLiteral: message)
        )
    }
}
