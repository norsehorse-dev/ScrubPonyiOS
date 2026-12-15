import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ScrubPonyCore

/// The Scrub tab: pick → progress → results, then export (Save to Photos /
/// Files / Share). Scrub options (strict, keep-orientation) live in the Settings
/// tab and are read from the shared `AppSettings`.
struct ScrubView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model = ScrubModel()

    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var isLoadingPicks = false

    // Export / share. Carrying the URLs in the sheet item (rather than a
    // separate @State) guarantees the picker is built with the files in hand —
    // otherwise it can open empty and the Files "Save" button greys out.
    private enum ActiveSheet: Identifiable {
        case share([URL])
        case export([URL])
        var id: String { switch self { case .share: return "share"; case .export: return "export" } }
    }
    @State private var activeSheet: ActiveSheet?

    @State private var isSaving = false
    @State private var saveMessage: String?
    @State private var showSaveAlert = false

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            switch model.phase {
            case .idle:
                idleView
            case let .processing(done, total):
                processingView(done: done, total: total)
            case let .done(summary):
                doneView(summary)
            }

            if isLoadingPicks || isSaving {
                loadingOverlay
            }
        }
        .tint(Palette.accent)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: true
        ) { result in
            if case let .success(urls) = result {
                model.scrub(urls.map { ScrubInput(url: $0) }, options: settings.scrubOptions)
            }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await loadAndScrub(items) }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case let .share(urls):  ShareSheet(items: urls)
            case let .export(urls): DocumentExporter(urls: urls)
            }
        }
        .alert(L.saveToPhotos, isPresented: $showSaveAlert, presenting: saveMessage) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    // MARK: - Idle

    private var idleView: some View {
        FitsOrScrolls { idleContent }
    }

    private var idleContent: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 8)
            wordmark
            Text(L.tagline)
                .font(.body)
                .foregroundStyle(Palette.dim)
                .multilineTextAlignment(.center)
                .padding(.top, 10)

            Spacer()

            ZStack {
                Circle().fill(Palette.panel).frame(width: 120, height: 120)
                Text("🐴").font(.spDisplay)
            }
            Text(L.headline)
                .font(.spTitle)
                .foregroundStyle(Palette.ink)
                .padding(.top, 20)
            Text(L.pickHint)
                .font(.subheadline)
                .foregroundStyle(Palette.dim)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .padding(.horizontal, 8)

            Spacer()

            PhotosPicker(
                selection: $photoItems,
                matching: .images,
                preferredItemEncoding: .current,
                photoLibrary: .shared()
            ) {
                primaryLabel(L.choosePhotos)
            }

            Button { showFileImporter = true } label: {
                secondaryLabel(L.pickFromFiles)
            }
            .padding(.top, 10)

            Text(L.privacyNote)
                .font(.footnote)
                .foregroundStyle(Palette.dim)
                .multilineTextAlignment(.center)
                .padding(.top, 14)

            if let error = model.setupError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Palette.danger)
                    .padding(.top, 8)
            }
        }
        .padding(24)
    }

    private var wordmark: some View {
        HStack(spacing: 0) {
            Text("Scrub").font(.spDisplay).foregroundStyle(Palette.ink)
            Text("Pony").font(.spDisplay).italic().foregroundStyle(Palette.accent)
        }
    }

    // MARK: - Processing

    private func processingView(done: Int, total: Int) -> some View {
        VStack(spacing: 16) {
            Text(L.working)
                .font(.spTitle)
                .foregroundStyle(Palette.ink)
            ProgressView(value: total == 0 ? 0 : Double(done) / Double(total))
                .tint(Palette.accent)
            Text(L.progress(done, total))
                .font(.body)
                .foregroundStyle(Palette.dim)
        }
        .padding(24)
    }

    // MARK: - Done

    private func doneView(_ summary: BatchSummary) -> some View {
        let outputs = summary.results.compactMap { $0.outputURL }
        return ScrollView {
            VStack(spacing: 12) {
                summaryPanel(summary).padding(.top, 8)

                Button {
                    saveToPhotos(outputs)
                } label: {
                    primaryLabel(L.saveToPhotos)
                }
                .disabled(outputs.isEmpty)
                .opacity(outputs.isEmpty ? 0.5 : 1)

                HStack(spacing: 10) {
                    Button {
                        activeSheet = .export(outputs)
                    } label: {
                        secondaryLabel(L.saveToFiles)
                    }
                    .disabled(outputs.isEmpty)

                    Button {
                        activeSheet = .share(outputs)
                    } label: {
                        secondaryLabel(L.share)
                    }
                    .disabled(outputs.isEmpty)
                }
                .opacity(outputs.isEmpty ? 0.5 : 1)

                Button(action: model.reset) {
                    Text(L.startOver)
                        .foregroundStyle(Palette.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .accessibilityIdentifier("startOverButton")

                Text(L.resultsHeader.uppercased())
                    .font(.spLabel)
                    .foregroundStyle(Palette.dim)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 4)

                ForEach(Array(summary.results.enumerated()), id: \.offset) { _, result in
                    resultRow(result)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private func summaryPanel(_ summary: BatchSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L.summaryCounts(summary.scrubbed, summary.alreadyClean, summary.unsupported, summary.failed))
                .font(.headline)
                .foregroundStyle(Palette.ink)
            if summary.bytesRemoved > 0 {
                summaryLine(L.summaryBytes(summary.bytesRemoved))
            }
            if summary.withGPS > 0 {
                summaryLine(L.summaryGps(summary.withGPS))
            }
            if summary.orientationPreserved > 0 {
                summaryLine(L.summaryOrientation(summary.orientationPreserved))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 16))
    }

    private func summaryLine(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Palette.dim)
    }

    private func resultRow(_ result: ScrubItemResult) -> some View {
        let badge = outcomeBadge(result.outcome)
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(result.displayName)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Text(result.message)
                    .font(.footnote)
                    .foregroundStyle(Palette.dim)
            }
            Spacer(minLength: 10)
            Text(badge.label)
                .font(.spLabel)
                .foregroundStyle(badge.color)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private func outcomeBadge(_ outcome: FileOutcome) -> (label: String, color: Color) {
        switch outcome {
        case .scrubbed:     return (L.outcomeScrubbed.uppercased(), Palette.success)
        case .alreadyClean: return (L.outcomeClean.uppercased(), Palette.accentBright)
        case .unsupported:  return (L.outcomeUnsupported.uppercased(), Palette.dim)
        case .failed:       return (L.outcomeFailed.uppercased(), Palette.danger)
        }
    }

    // MARK: - Shared button labels

    private func primaryLabel(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Palette.onAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14))
    }

    private func secondaryLabel(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Palette.ink)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 52)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.line, lineWidth: 1))
    }

    private var loadingOverlay: some View {
        ZStack {
            Palette.background.opacity(0.7).ignoresSafeArea()
            ProgressView().tint(Palette.accent)
        }
    }

    // MARK: - Save to Photos

    private func saveToPhotos(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        isSaving = true
        Task {
            let result = await PhotoSaver.save(urls)
            await MainActor.run {
                isSaving = false
                saveMessage = message(for: result)
                showSaveAlert = true
            }
        }
    }

    private func message(for result: PhotoSaveResult) -> String {
        switch result {
        case let .saved(count):
            return count == 1 ? L.photosSavedOne : L.photosSavedMany(count)
        case let .partial(saved, failed):
            return L.photosPartial(saved, failed)
        case .permissionDenied:
            return L.photosDenied
        case let .failed(message):
            return message
        }
    }

    // MARK: - Loading picked photos

    /// PhotosPicker hands back opaque items; get each one as a file so the
    /// engine has a real path and the photo's own name (IMG_1234.HEIC) comes
    /// with it, then scrub. This needs no library access. When the picker gives
    /// no real name, the item gets a camera-style IMG_#### name. The core
    /// detects the format from the bytes, so the extension here only affects
    /// the name.
    @MainActor
    private func loadAndScrub(_ items: [PhotosPickerItem]) async {
        isLoadingPicks = true
        defer {
            isLoadingPicks = false
            photoItems = []
        }

        var inputs: [ScrubInput] = []
        let tempDir = FileManager.default.temporaryDirectory
        for item in items {
            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
            if let picked = try? await item.loadTransferable(type: PickedPhotoFile.self) {
                let name = OutputNaming.shownName(picked.name, fallbackExt: ext)
                inputs.append(ScrubInput(url: picked.url, displayName: name))
                continue
            }
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let name = OutputNaming.neutralName(ext: ext)
            let url = tempDir.appendingPathComponent(UUID().uuidString)
            do {
                try data.write(to: url)
                inputs.append(ScrubInput(url: url, displayName: name))
            } catch {
                continue
            }
        }
        if !inputs.isEmpty {
            model.scrub(inputs, options: settings.scrubOptions)
        }
    }
}

/// A picked photo received as a file, so the name the library hands over comes
/// with the bytes. The file is copied out because the one the system provides
/// is removed as soon as the transfer closure returns.
private struct PickedPhotoFile: Transferable {
    let url: URL
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedPhotoFile(url: dest, name: received.file.lastPathComponent)
        }
    }
}

#Preview {
    ScrubView()
        .environmentObject(AppSettings())
        .preferredColorScheme(.dark)
}
