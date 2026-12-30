import SwiftUI
import SwiftData

struct SeriesDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var series: TVSeries
    @State private var selectedEpisode: Episode?
    @State private var showDeleteAlert = false
    private var seasons: [Int] { Array(Set(series.episodes.map(\.seasonNumber))).sorted() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ZStack(alignment: .bottomLeading) {
                    PosterView(path: series.backdropPath ?? series.posterPath).frame(height: 245).overlay(LinearGradient(colors: [.clear, .black], startPoint: .center, endPoint: .bottom))
                    VStack(alignment: .leading, spacing: 7) { Text(series.name).font(.largeTitle.bold()); Text(series.firstAirDate.isEmpty ? series.status : String(series.firstAirDate.prefix(4))).font(.subheadline).foregroundStyle(.white.opacity(0.75)); Label("\(series.watchedCount) de \(series.episodes.count) episodios", systemImage: "play.rectangle").font(.caption.bold()) }.padding(18)
                }.clipShape(RoundedRectangle(cornerRadius: 18))
                ProgressView(value: series.progress).tint(.red)
                if !series.overview.isEmpty { VStack(alignment: .leading, spacing: 7) { Text("SINOPSIS").font(.caption.bold()).tracking(1.4).foregroundStyle(.secondary); Text(series.overview).font(.subheadline).foregroundStyle(.white.opacity(0.85)) } }
                ForEach(seasons, id: \.self) { season in
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Temporada \(season)").font(.title3.bold()).padding(.top, 8)
                        ForEach(series.episodes.filter { $0.seasonNumber == season }.sorted { $0.episodeNumber < $1.episodeNumber }) { episode in
                            Button { selectedEpisode = episode } label: { EpisodeRow(episode: episode) }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(.horizontal, 16).padding(.bottom, 35)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu { Button { series.isFavorite.toggle(); try? context.save() } label: { Label(series.isFavorite ? "Quitar favorito" : "Añadir a favoritos", systemImage: "heart") }; Button(role: .destructive) { showDeleteAlert = true } label: { Label("Eliminar serie", systemImage: "trash") } } label: { Image(systemName: "ellipsis.circle") } } }
        .sheet(item: $selectedEpisode) { episode in EpisodeProgressView(episode: episode) }
        .alert("Eliminar serie", isPresented: $showDeleteAlert) { Button("Cancelar", role: .cancel) {}; Button("Eliminar", role: .destructive) { context.delete(series); try? context.save() } } message: { Text("Se eliminará la serie y todo su progreso guardado.") }
    }
}

struct EpisodeRow: View {
    let episode: Episode
    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .center) { PosterView(path: episode.stillPath).frame(width: 112, height: 68).clipShape(RoundedRectangle(cornerRadius: 8)); if episode.isWatched { Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green).shadow(radius: 4) } }
            VStack(alignment: .leading, spacing: 4) { Text("E\(episode.episodeNumber) · \(episode.name)").font(.subheadline.bold()).lineLimit(2); Text(episode.overview.isEmpty ? "Sin descripción disponible" : episode.overview).font(.caption).foregroundStyle(.secondary).lineLimit(2); if episode.positionSeconds > 0 && !episode.isWatched { Text("Última posición: \(timeString(episode.positionSeconds))").font(.caption2).foregroundStyle(.red) } }
            Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.padding(10).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
    }
    private func timeString(_ seconds: Int) -> String { String(format: "%02d:%02d", seconds / 60, seconds % 60) }
}

struct EpisodeProgressView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var episode: Episode
    @State private var minuteText = ""
    @State private var secondText = ""
    var body: some View {
        NavigationStack {
            Form {
                Section("Capítulo") { LabeledContent("Temporada", value: "\(episode.seasonNumber)"); LabeledContent("Episodio", value: "\(episode.episodeNumber)"); Text(episode.name).font(.headline); if let runtime = episode.runtime { LabeledContent("Duración", value: "\(runtime) min") } }
                Section("Tu progreso") {
                    Toggle("Capítulo terminado", isOn: $episode.isWatched)
                    if !episode.isWatched {
                        HStack { TextField("Minutos", text: $minuteText).keyboardType(.numberPad); Text(":"); TextField("Segundos", text: $secondText).keyboardType(.numberPad) }
                        Text("Guarda el minuto donde pausaste el capítulo.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section { Button { save() } label: { Text("Guardar progreso").frame(maxWidth: .infinity) }.listRowBackground(Color.red).foregroundStyle(.white) }
            }
            .scrollContentBackground(.hidden).background(Color.black)
            .navigationTitle("Actualizar capítulo").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cerrar") { dismiss() } } }
            .onAppear { minuteText = String(episode.positionSeconds / 60); secondText = String(episode.positionSeconds % 60) }
        }.preferredColorScheme(.dark)
    }
    private func save() {
        if episode.isWatched { episode.positionSeconds = 0; episode.watchedAt = .now }
        else { let minutes = max(0, Int(minuteText) ?? 0); let seconds = min(59, max(0, Int(secondText) ?? 0)); episode.positionSeconds = minutes * 60 + seconds; episode.watchedAt = nil }
        try? context.save(); dismiss()
    }
}
