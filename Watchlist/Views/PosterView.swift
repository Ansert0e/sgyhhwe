import SwiftUI

struct PosterView: View {
    let path: String?
    var body: some View {
        AsyncImage(url: TMDBService.shared.imageURL(path)) { phase in
            switch phase {
            case .success(let image): image.resizable().scaledToFill()
            case .empty: ZStack { Color.white.opacity(0.07); Image(systemName: "tv").font(.largeTitle).foregroundStyle(.white.opacity(0.3)) }
            default: ZStack { Color.white.opacity(0.07); Image(systemName: "film").foregroundStyle(.white.opacity(0.3)) }
            }
        }
        .clipped()
    }
}
