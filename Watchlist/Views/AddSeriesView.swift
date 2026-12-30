import SwiftUI
import SwiftData

struct AddSeriesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var searchText = ""
    @State private var results: [TMDBSeriesResult] = []
    @State private var isSearching = false
    @State private var importingID: Int?
    @State private var errorMessage: String?
    @State private var manualName = ""
    @State private var showManual = false
    private let service = TMDBService.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); TextField("Buscar serie…", text: $searchText).submitLabel(.search).onSubmit { Task { await search() } }; if !searchText.isEmpty { Button { searchText = ""; results = [] } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) } } }.padding(13).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal)
                if !service.hasAPIKey {
                    ContentUnavailableView("Falta tu clave TMDB", systemImage: "key.fill", description: Text("Configúrala en Ajustes para buscar e importar series."))
                } else if isSearching { ProgressView("Buscando series…").tint(.red).frame(maxHeight: .infinity) }
                else if results.isEmpty { ContentUnavailableView("Busca tu próxima serie", systemImage: "tv", description: Text("Encontraremos su portada, sinopsis y episodios automáticamente.")) }
                else { List(results) { result in
                    HStack(spacing: 12) {
                        PosterView(path: result.poster_path).frame(width: 62, height: 92).clipShape(RoundedRectangle(cornerRadius: 7))
                        VStack(alignment: .leading, spacing: 5) { Text(result.name).font(.headline); Text(String(result.first_air_date?.prefix(4) ?? "Sin fecha")).font(.caption).foregroundStyle(.secondary); Text(result.overview).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        Spacer(minLength: 0)
                        Button { Task { await add(result) } } label: { if importingID == result.id { ProgressView() } else { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.red) } }.disabled(importingID != nil)
                    }.listRowBackground(Color.clear)
                }.listStyle(.plain) }
                if let errorMessage { Text(errorMessage).font(.footnote).foregroundStyle(.red).padding(.horizontal) }
                Button("Agregar manualmente") { showManual = true }.font(.footnote).foregroundStyle(.secondary).padding(.bottom, 8)
            }
            .background(Color.black)
            .navigationTitle("Añadir serie").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cerrar") { dismiss() } } }
            .alert("Agregar serie", isPresented: $showManual) { TextField("Nombre", text: $manualName); Button("Cancelar", role: .cancel) {}; Button("Agregar") { addManual() } } message: { Text("La serie se guardará sin episodios importados.") }
        }.preferredColorScheme(.dark)
    }
    private func search() async {
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isSearching = true; errorMessage = nil
        do { results = try await service.searchSeries(searchText) } catch { errorMessage = error.localizedDescription }
        isSearching = false
    }
    private func add(_ result: TMDBSeriesResult) async {
        do {
            if try context.fetch(FetchDescriptor<TVSeries>()).contains(where: { $0.id == result.id }) { errorMessage = "Esta serie ya está en tu biblioteca."; return }
            importingID = result.id
            try await service.importSeries(result, into: context)
            dismiss()
        } catch { errorMessage = error.localizedDescription }
        importingID = nil
    }
    private func addManual() {
        let name = manualName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        context.insert(TVSeries(id: Int.random(in: 1_000_000...9_999_999), name: name))
        try? context.save(); dismiss()
    }
}
