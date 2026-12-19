import SwiftUI
import UniformTypeIdentifiers

enum MusicDrop {
    static let songType = UTType(exportedAs: "local.melo.song-selection", conformingTo: .data)

    static func provider(_ ids: [UUID]) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: songType.identifier, visibility: .ownProcess) { complete in
            do { complete(try JSONEncoder().encode(ids), nil) }
            catch { complete(nil, error) }
            return nil
        }
        return provider
    }

    static func songs(_ items: [NSItemProvider], perform: @escaping @MainActor ([UUID]) -> Void) -> Bool {
        guard let provider = items.first(where: { $0.hasItemConformingToTypeIdentifier(songType.identifier) })
        else { return false }
        provider.loadDataRepresentation(forTypeIdentifier: songType.identifier) { data, _ in
            guard let data, let ids = try? JSONDecoder().decode([UUID].self, from: data) else { return }
            DispatchQueue.main.async { perform(ids) }
        }
        return true
    }

    @MainActor
    static func files(_ items: [NSItemProvider], to destination: CollectionID, in model: DodoriModel) -> Bool {
        let providers = items.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !providers.isEmpty else { return false }
        // Start every load during the drop, but assemble URLs in Finder's original order.
        let group = DispatchGroup()
        var urls = [URL?](repeating: nil, count: providers.count)
        for (index, provider) in providers.enumerated() {
            group.enter()
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                DispatchQueue.main.async {
                    urls[index] = url
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            let files = urls.compactMap { $0 }.filter(\.isFileURL)
            if files.isEmpty { model.notify(.dropFailed) }
            else { model.importFiles(files, to: destination) }
        }
        return true
    }
}

extension View {
    func fileDrop(in model: DodoriModel, to collection: CollectionID, targeted: Binding<Bool>) -> some View {
        onDrop(of: [.fileURL], isTargeted: targeted) { providers in
            MusicDrop.files(providers, to: collection, in: model)
        }
    }
}
