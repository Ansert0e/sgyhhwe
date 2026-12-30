
import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppAppearanceSettings.self) private var appearance

    @Query(sort: \TVSeries.dateAdded, order: .reverse)
    private var series: [TVSeries]

    @State private var showingAdd = false
    @State private var showingSettings = false
    @State private var selectedFilter = "Todo"

    private let filters = ["Todo", "Viendo", "Terminadas"]

    private let backgroundColor = Color(
        red: 32 / 255,
        green: 33 / 255,
        blue: 36 / 255
    )

    private var visibleSeries: [TVSeries] {
        switch selectedFilter {
        case "Viendo":
            return series.filter {
                !$0.episodes.isEmpty &&
                $0.watchedCount < $0.episodes.count &&
                ($0.watchedCount > 0 ||
                 $0.episodes.contains { $0.positionSeconds > 0 })
            }

        case "Terminadas":
            return series.filter {
                !$0.episodes.isEmpty &&
                $0.watchedCount == $0.episodes.count
            }

        default:
            return series
        }
    }

    private var columns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let horizontalPadding = min(
                    max(geometry.size.width * 0.045, 16),
                    28
                )

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        header
                        providerButton

                        if let featured = series.first(where: {
                            $0.nextEpisode != nil
                        }) {
                            continueWatching(featured)
                        }

                        libraryHeader

                        Picker("Filtro", selection: $selectedFilter) {
                            ForEach(filters, id: \.self) {
                                Text($0)
                            }
                        }
                        .pickerStyle(.segmented)

                        if visibleSeries.isEmpty {
                            emptyState
                        } else {
                            LazyVGrid(columns: columns, spacing: 18) {
                                ForEach(visibleSeries) { item in
                                    NavigationLink {
                                        SeriesDetailView(series: item)
                                    } label: {
                                        SeriesPosterCard(series: item)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        stats
                    }
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, 18)
                    .padding(.bottom, 30)
                    .frame(maxWidth: 650)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height, alignment: .top)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .background(backgroundColor)
            }
            .background(backgroundColor)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingAdd) {
                AddSeriesView()
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
        .background(backgroundColor.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var providerButton: some View {
        NavigationLink {
            ProviderCatalogView()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "play.rectangle.on.rectangle.fill")
                    .font(.title2)
                    .foregroundStyle(.red)
                    .frame(width: 42, height: 42)
                    .background(
                        .white.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 12)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Explorar proveedores")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)

                    Text("Series, películas y canales")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(
                .white.opacity(0.055),
                in: RoundedRectangle(cornerRadius: 15)
            )
        }
        .buttonStyle(.plain)
    }

    private var libraryHeader: some View {
        HStack {
            Text("Mi biblioteca")
                .font(.title2.bold())

            Spacer()

            Button {
                showingAdd = true
            } label: {
                Label("Añadir", systemImage: "plus")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.red, in: Capsule())
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("WATCHLIST")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(.red)

                Text("Tu universo de series")
                    .font(.system(size: 30, weight: .bold))
                    .minimumScaleFactor(0.75)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        .white.opacity(0.10),
                        in: Circle()
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func continueWatching(_ item: TVSeries) -> some View {
        NavigationLink {
            SeriesDetailView(series: item)
        } label: {
            ZStack(alignment: .bottomLeading) {
                PosterView(path: item.backdropPath ?? item.posterPath)
                    .frame(height: 190)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.9)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                    }

                VStack(alignment: .leading, spacing: 7) {
                    Text("CONTINUAR VIENDO")
                        .font(.caption2.bold())
                        .tracking(1.5)
                        .foregroundStyle(.white.opacity(0.75))

                    Text(item.name)
                        .font(.title2.bold())
                        .lineLimit(2)

                    if let ep = item.nextEpisode {
                        Text("T\(ep.seasonNumber) · E\(ep.episodeNumber)  \(ep.name)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                    }

                    ProgressView(value: item.progress)
                        .tint(.red)
                        .frame(maxWidth: 210)
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(alignment: .topTrailing) {
                Image(systemName: "play.fill")
                    .font(.title3)
                    .padding(14)
                    .background(.black.opacity(0.45), in: Circle())
                    .padding(12)
            }
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "popcorn.fill")
                .font(.system(size: 42))
                .foregroundStyle(.red)

            Text("Tu próxima maratón empieza aquí")
                .font(.headline)
                .multilineTextAlignment(.center)

            Text("Añade una serie para organizar temporadas, capítulos y progreso.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Buscar una serie") {
                showingAdd = true
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 42)
    }

    private var stats: some View {
        let watched = series.reduce(0) {
            $0 + $1.watchedCount
        }

        let completedSeriesCount = series.filter {
            !$0.episodes.isEmpty &&
            $0.watchedCount == $0.episodes.count
        }.count

        return HStack(spacing: 10) {
            statCard("Series", value: "\(series.count)", icon: "tv")
            statCard("Capítulos", value: "\(watched)", icon: "checkmark.circle.fill")
            statCard("Terminadas", value: "\(completedSeriesCount)", icon: "trophy.fill")
        }
    }

    private func statCard(
        _ title: String,
        value: String,
        icon: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.red)

            Text(value)
                .font(.title2.bold())

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            .white.opacity(0.07),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }
}

struct SeriesPosterCard: View {
    let series: TVSeries

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomLeading) {
                PosterView(path: series.posterPath)
                    .aspectRatio(2/3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                if series.progress > 0 {
                    ProgressView(value: series.progress)
                        .tint(.red)
                        .padding(7)
                        .background(.black.opacity(0.7))
                }
            }

            Text(series.name)
                .font(.caption.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Text("\(series.watchedCount)/\(series.episodes.count) episodios")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
