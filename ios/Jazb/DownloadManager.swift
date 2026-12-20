import Foundation
import AVFoundation
import UserNotifications

/// One in-flight download shown in the Queue tab.
struct ActiveDownload: Identifiable {
    let id = UUID()
    var title: String
    var sourceURL: URL
    var format: DownloadFormat
    var isHLS: Bool
    var progress: Double = 0
    var status: DownloadStatus = .downloading
    /// Adaptive pair (YouTube): the audio stream still to fetch after the video leg.
    var audioCompanion: URL? = nil
    /// Adaptive pair: the first leg's file, staged outside Downloads until the remux.
    var stagedFile: URL? = nil
    /// The candidate's kind, fixed when the download starts and NEVER
    /// recomputed from the stream URL: engine stream URLs are extensionless,
    /// and URL-extension logic would downgrade a video to a "file".
    var kind: MediaKind = .file
    /// Engine streams only: the User-Agent of the client that minted the
    /// stream URLs (googlevideo expects it on every chunk request).
    var userAgent: String? = nil
    /// Engine streams only: the page the streams were resolved from, used
    /// to re-resolve once when a stream URL is refused mid-download.
    var pageURL: URL? = nil
    /// Request context carried from the candidate (chunked downloads and
    /// restarts reuse exactly what the resolver captured).
    var referer: String? = nil
    var cookieHeader: String? = nil
    /// Artwork for the content, carried into the history entry on completion.
    var thumbnailURL: URL? = nil
    /// L10n key explaining a failure, shown in the Queue while the failed
    /// item stays visible (failures never become fake history entries).
    var failureReasonKey: String? = nil
}

/// Downloads engine for iOS:
/// - Direct files: background URLSession (survives the app being backgrounded),
///   saved into Documents/Downloads (visible in the Files app).
/// - HLS: AVAssetDownloadTask into the system media store, then an
///   AVAssetExportSession export to MP4 in Downloads; if the export fails the
///   asset is kept for in-app playback and the history entry says so.
/// - "MP3 — audio only" runs the bundled LAME pipeline (see MP3Encoder):
///   the finished file is decoded to PCM and encoded to a real .mp3.
///   An M4A export survives only as a labelled fallback when MP3 encoding
///   is impossible for a given file.
/// - Engine streams (YouTube/googlevideo): fetched by a chunked ranged
///   downloader on a foreground session — bounded 2 MiB Range requests,
///   the minting client's User-Agent, and one automatic re-resolve when a
///   URL is refused (403). Plain GETs are refused by googlevideo.
/// - Adaptive YouTube pairs (video-only + audio-only streams) are downloaded
///   as two legs of one queue item and remuxed into a single standard MP4
///   with an AVAssetReader + AVAssetWriter passthrough pipeline. If the
///   remux fails the item fails honestly — a soundless video-only file is
///   never recorded as a completed download.
/// Completion notifications honour the Settings toggle (default ON).
final class DownloadManager: NSObject, ObservableObject {
    static let shared = DownloadManager()

    @Published private(set) var active: [ActiveDownload] = []

    var historyStore: HistoryStore?
    var backgroundCompletionHandler: (() -> Void)?

    private var fileSession: URLSession!
    private var streamSession: URLSession!
    private var hlsSession: AVAssetDownloadURLSession!
    private var fileTasks: [UUID: URLSessionDownloadTask] = [:]
    private var hlsTasks: [UUID: AVAssetDownloadTask] = [:]
    private var resumeData: [UUID: Data] = [:]
    /// Where each HLS asset landed, keyed by download id.
    private var hlsLocations: [UUID: URL] = [:]

    private struct TaskMeta: Codable {
        var title: String
        var format: DownloadFormat
    }

    override init() {
        super.init()
        let fileConfig = URLSessionConfiguration.background(withIdentifier: "com.bakrdev.jazb.downloads")
        fileConfig.isDiscretionary = false
        fileSession = URLSession(configuration: fileConfig, delegate: self, delegateQueue: nil)
        streamSession = URLSession(configuration: .default)
        let hlsConfig = URLSessionConfiguration.background(withIdentifier: "com.bakrdev.jazb.hls")
        hlsSession = AVAssetDownloadURLSession(configuration: hlsConfig, assetDownloadDelegate: self, delegateQueue: nil)
        restoreTasks()
    }

    // MARK: - Starting downloads

    func start(candidate: StreamCandidate, title: String, format: DownloadFormat) {
        let displayTitle = title.isEmpty ? candidate.url.lastPathComponent : title
        if candidate.kind == .manifest, candidate.url.pathExtension.lowercased() == "m3u8" {
            startHLS(candidate: candidate, title: displayTitle, format: format)
            return
        }
        // Adaptive pair handling: for "MP3 — audio only" only the audio
        // stream is downloaded; for "Video" both legs are fetched and remuxed.
        var working = candidate
        var companion: URL? = nil
        if let comp = candidate.audioCompanion {
            if format == .audioOnly {
                working = StreamCandidate(url: comp, kind: .audio, label: candidate.label,
                                          priority: candidate.priority, referer: candidate.referer)
                // The companion is an engine stream too: it inherits the
                // minting client's identity and the re-resolve page.
                working.userAgent = candidate.userAgent
                working.pageURL = candidate.pageURL
                working.transferSize = candidate.audioCompanionSize
                working.cookieHeader = candidate.cookieHeader
                working.thumbnailURL = candidate.thumbnailURL
            } else {
                companion = comp
            }
        }

        var item = ActiveDownload(title: displayTitle, sourceURL: working.url, format: format, isHLS: false)
        item.audioCompanion = companion
        item.thumbnailURL = candidate.thumbnailURL
        item.kind = working.kind
        item.userAgent = working.userAgent
        item.pageURL = working.pageURL
        item.referer = working.referer
        item.cookieHeader = working.cookieHeader

        // Engine streams go through the chunked ranged downloader:
        // googlevideo refuses the plain GETs a download task would send.
        if working.userAgent != nil {
            DispatchQueue.main.async { self.active.append(item) }
            startChunkedLeg(item: item, url: working.url,
                            leg: companion != nil ? .pairVideo : .single,
                            baseBytes: 0,
                            estimateTotal: working.transferSize,
                            companion: companion,
                            audioCompanionSize: candidate.audioCompanionSize)
            return
        }

        var request = URLRequest(url: working.url)
        request.setValue(Resolver.userAgent, forHTTPHeaderField: "User-Agent")
        if let referer = working.referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        if let cookie = working.cookieHeader { request.setValue(cookie, forHTTPHeaderField: "Cookie") }

        let task = fileSession.downloadTask(with: request)
        if let meta = try? JSONEncoder().encode(TaskMeta(title: displayTitle, format: format)) {
            task.taskDescription = String(data: meta, encoding: .utf8)
        }
        fileTasks[item.id] = task
        DispatchQueue.main.async { self.active.append(item) }
        task.resume()
    }

    private func startHLS(candidate: StreamCandidate, title: String, format: DownloadFormat) {
        let asset = AVURLAsset(url: candidate.url)
        guard let task = hlsSession.makeAssetDownloadTask(asset: asset,
                                                           assetTitle: title,
                                                           assetArtworkData: nil,
                                                           options: nil) else { return }
        var item = ActiveDownload(title: title, sourceURL: candidate.url, format: format, isHLS: true)
        item.thumbnailURL = candidate.thumbnailURL
        item.kind = candidate.kind
        hlsTasks[item.id] = task
        DispatchQueue.main.async { self.active.append(item) }
        task.resume()
    }

    // MARK: - Pause / resume / cancel

    func pause(_ item: ActiveDownload) {
        if let state = chunked[item.id] {
            // Chunked: stop the loop; the partial file and byte count are
            // kept, so resume continues from the exact offset.
            state.stopped = true
            state.task?.cancel()
            update(item.id) { $0.status = .paused }
        } else if item.isHLS {
            hlsTasks[item.id]?.suspend()
            update(item.id) { $0.status = .paused }
        } else if let task = fileTasks[item.id] {
            task.cancel { [weak self] data in
                if let data { self?.resumeData[item.id] = data }
                self?.update(item.id) { $0.status = .paused }
            }
        }
    }

    func resume(_ item: ActiveDownload) {
        if let state = chunked[item.id] {
            state.stopped = false
            update(item.id) { $0.status = .downloading }
            runChunkedLoop(id: item.id)
        } else if item.isHLS {
            hlsTasks[item.id]?.resume()
            update(item.id) { $0.status = .downloading }
        } else if let data = resumeData[item.id] {
            let task = fileSession.downloadTask(withResumeData: data)
            fileTasks[item.id] = task
            resumeData[item.id] = nil
            update(item.id) { $0.status = .downloading }
            task.resume()
        } else {
            // No resume data survived (e.g. app was killed): restart from scratch.
            // The kind is the one fixed at start — never recomputed from the URL.
            var candidate = StreamCandidate(url: item.sourceURL, kind: item.kind, label: item.title)
            candidate.userAgent = item.userAgent
            candidate.pageURL = item.pageURL
            candidate.referer = item.referer
            candidate.cookieHeader = item.cookieHeader
            remove(item)
            start(candidate: candidate, title: item.title, format: item.format)
        }
    }

    func cancel(_ item: ActiveDownload) {
        if let state = chunked[item.id] {
            state.stopped = true
            state.task?.cancel()
            try? FileManager.default.removeItem(at: state.file)
            chunked[item.id] = nil
        }
        fileTasks[item.id]?.cancel()
        hlsTasks[item.id]?.cancel()
        fileTasks[item.id] = nil
        hlsTasks[item.id] = nil
        if let staged = item.stagedFile {
            try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
        }
        remove(item)
    }

    // MARK: - Helpers

    private func update(_ id: UUID, _ mutate: @escaping (inout ActiveDownload) -> Void) {
        DispatchQueue.main.async {
            guard let idx = self.active.firstIndex(where: { $0.id == id }) else { return }
            mutate(&self.active[idx])
        }
    }

    private func remove(_ item: ActiveDownload) {
        DispatchQueue.main.async { self.active.removeAll { $0.id == item.id } }
    }

    private func id(for task: URLSessionTask) -> UUID? {
        if let dt = task as? URLSessionDownloadTask {
            return fileTasks.first(where: { $0.value === dt })?.key
        }
        if let at = task as? AVAssetDownloadTask {
            return hlsTasks.first(where: { $0.value === at })?.key
        }
        return nil
    }

    private func restoreTasks() {
        fileSession.getAllTasks { [weak self] tasks in
            guard let self else { return }
            for case let task as URLSessionDownloadTask in tasks {
                var title = task.originalRequest?.url?.lastPathComponent ?? "Jazb"
                var format: DownloadFormat = .video
                if let desc = task.taskDescription,
                   let data = desc.data(using: .utf8),
                   let meta = try? JSONDecoder().decode(TaskMeta.self, from: data) {
                    title = meta.title
                    format = meta.format
                }
                guard let url = task.originalRequest?.url else { continue }
                var item = ActiveDownload(title: title, sourceURL: url, format: format, isHLS: false)
                item.kind = Resolver.kind(for: url)
                self.fileTasks[item.id] = task
                DispatchQueue.main.async { self.active.append(item) }
            }
        }
    }

    /// Moves a finished file download into Documents/Downloads, extracts audio
    /// when asked, records history and notifies. Adaptive pairs are handled
    /// leg by leg: the video leg is staged, the audio leg fetched under the
    /// same queue item, then both are merged into one MP4.
    private func finishFileDownload(id: UUID, tempLocation: URL, suggestedName: String?, response: URLResponse?) {
        guard let idx = active.firstIndex(where: { $0.id == id }) else { return }
        var item = active[idx]

        // Integrity gate, before anything is staged, moved or recorded:
        // servers love answering a stream request with an HTML page (a
        // login wall, an error page, the watch page itself). An HTML page
        // is NOT a download — fail the item honestly, keep it visible in
        // the Queue with the reason, and write no history entry.
        if Self.isHTMLPayload(response: response, file: tempLocation) {
            failInQueue(item: item, reasonKey: "error_html_page")
            return
        }

        // Pair, video leg finished: stage it and fetch the audio leg.
        if item.format == .video, let companion = item.audioCompanion {
            guard let staged = stage(tempLocation: tempLocation, id: item.id, name: "video.mp4") else {
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            }
            item.audioCompanion = nil
            item.stagedFile = staged
            item.progress = 0.5
            replace(item)
            if item.userAgent != nil {
                startChunkedLeg(item: item, url: companion, leg: .pairAudio,
                                baseBytes: fileSize(staged), estimateTotal: nil,
                                companion: nil, audioCompanionSize: nil)
            } else {
                var request = URLRequest(url: companion)
                request.setValue(Resolver.userAgent, forHTTPHeaderField: "User-Agent")
                let task = fileSession.downloadTask(with: request)
                fileTasks[item.id] = task
                task.resume()
            }
            return
        }

        // Pair, audio leg finished: remux with the staged video. A failed
        // remux fails the item honestly — the soundless video-only stream
        // is never kept as a "completed" download.
        if item.format == .video, let stagedVideo = item.stagedFile {
            item.stagedFile = nil
            replace(item)
            guard let stagedAudio = stage(tempLocation: tempLocation, id: item.id, name: "audio.m4a") else {
                try? FileManager.default.removeItem(at: stagedVideo.deletingLastPathComponent())
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            }
            remux(video: stagedVideo, audio: stagedAudio, title: item.title) { [weak self] merged in
                guard let self else { return }
                try? FileManager.default.removeItem(at: stagedVideo.deletingLastPathComponent())
                if let merged {
                    self.complete(item: item, entry: HistoryEntry(
                        title: item.title, sourceURL: item.sourceURL.absoluteString,
                        fileName: merged.lastPathComponent, kind: .video, status: .completed,
                        fileSize: self.fileSize(merged)))
                } else {
                    self.failInQueue(item: item, reasonKey: "error_stream_failed")
                }
            }
            return
        }

        // Single file.
        let rawName = suggestedName ?? item.sourceURL.lastPathComponent
        let baseName = AppFiles.sanitized(rawName.isEmpty ? item.title : rawName)
        let dest = AppFiles.uniqueURL(for: baseName)
        do {
            try FileManager.default.moveItem(at: tempLocation, to: dest)
        } catch {
            complete(item: item, entry: HistoryEntry(title: item.title, sourceURL: item.sourceURL.absoluteString,
                                                     kind: item.kind, status: .failed))
            return
        }
        if item.format == .audioOnly {
            finishAudioOnly(item: item, file: dest)
        } else {
            complete(item: item, entry: HistoryEntry(
                title: item.title, sourceURL: item.sourceURL.absoluteString,
                fileName: dest.lastPathComponent, kind: item.kind,
                status: .completed, fileSize: fileSize(dest)))
        }
    }

    /// "MP3 — audio only": the LAME pipeline first; an M4A export is only a
    /// labelled fallback, and if that fails too the original file is kept
    /// (also labelled). A file that already is MP3 is kept untouched.
    private func finishAudioOnly(item: ActiveDownload, file: URL) {
        if file.pathExtension.lowercased() == "mp3" {
            complete(item: item, entry: HistoryEntry(
                title: item.title, sourceURL: item.sourceURL.absoluteString,
                fileName: file.lastPathComponent, kind: .audio, status: .completed,
                fileSize: fileSize(file)))
            return
        }
        MP3Encoder.encodeMP3(from: file, title: item.title) { [weak self] mp3 in
            guard let self else { return }
            if let mp3 {
                try? FileManager.default.removeItem(at: file)
                self.complete(item: item, entry: HistoryEntry(
                    title: item.title, sourceURL: item.sourceURL.absoluteString,
                    fileName: mp3.lastPathComponent, kind: .audio, status: .completed,
                    fileSize: self.fileSize(mp3)))
                return
            }
            self.exportAudio(from: file) { m4a in
                if let m4a {
                    try? FileManager.default.removeItem(at: file)
                    self.complete(item: item, entry: HistoryEntry(
                        title: item.title, sourceURL: item.sourceURL.absoluteString,
                        fileName: m4a.lastPathComponent, kind: .audio, status: .completed,
                        fileSize: self.fileSize(m4a), note: "note_mp3_fallback"))
                } else {
                    // "Kept the original" is only honest when the original
                    // is verified real media. Anything else (an error page
                    // or payload that slipped through) is a failure: the
                    // file is deleted and the item stays failed in Queue.
                    self.verifyIsMedia(file) { isMedia in
                        if isMedia {
                            self.complete(item: item, entry: HistoryEntry(
                                title: item.title, sourceURL: item.sourceURL.absoluteString,
                                fileName: file.lastPathComponent, kind: item.kind,
                                status: .completed, fileSize: self.fileSize(file), note: "note_audio_failed"))
                        } else {
                            try? FileManager.default.removeItem(at: file)
                            self.failInQueue(item: item, reasonKey: "error_not_media")
                        }
                    }
                }
            }
        }
    }

    /// True when what arrived is an HTML page, not media: either the HTTP
    /// response says so (Content-Type), or the payload itself starts with
    /// an HTML doctype/root tag (some servers lie about Content-Type, so
    /// the bytes get the final word).
    private static func isHTMLPayload(response: URLResponse?, file: URL) -> Bool {
        if let mime = (response as? HTTPURLResponse)?.mimeType?.lowercased(),
           mime == "text/html" || mime == "application/xhtml+xml" {
            return true
        }
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 512), !data.isEmpty else { return false }
        var text = String(decoding: data, as: UTF8.self).lowercased()
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        return text.hasPrefix("<!doctype") || text.hasPrefix("<html")
    }

    /// Fails a download in place: the item STAYS in the Queue in a failed
    /// state with a short reason (the user dismisses it with Delete), any
    /// staged pair files are cleaned up, and NO history entry is written —
    /// a failed download must never be recorded as a success.
    private func failInQueue(item: ActiveDownload, reasonKey: String) {
        if let state = chunked[item.id] {
            state.stopped = true
            state.task?.cancel()
            try? FileManager.default.removeItem(at: state.file)
            chunked[item.id] = nil
        }
        if let staged = item.stagedFile {
            try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
        }
        fileTasks[item.id] = nil
        hlsTasks[item.id] = nil
        resumeData[item.id] = nil
        update(item.id) {
            $0.status = .failed
            $0.failureReasonKey = reasonKey
            $0.stagedFile = nil
            $0.audioCompanion = nil
        }
    }

    /// Real-media check used before an audio job may "keep the original":
    /// the file must actually contain an audio or video track. An HTML
    /// page or error payload has neither and fails instead of being kept.
    private func verifyIsMedia(_ file: URL, completion: @escaping (Bool) -> Void) {
        let asset = AVURLAsset(url: file)
        Task {
            let audio = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
            let video = (try? await asset.loadTracks(withMediaType: .video)) ?? []
            completion(!audio.isEmpty || !video.isEmpty)
        }
    }

    /// Moves a pair leg's temp file into a per-download staging folder.
    private func stage(tempLocation: URL, id: UUID, name: String) -> URL? {
        let dir = AppFiles.supportDir.appendingPathComponent("merge-\(id.uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(name)
        do {
            try FileManager.default.moveItem(at: tempLocation, to: dest)
            return dest
        } catch { return nil }
    }

    private func replace(_ item: ActiveDownload) {
        DispatchQueue.main.async {
            if let idx = self.active.firstIndex(where: { $0.id == item.id }) {
                self.active[idx] = item
            }
        }
    }

    private func activeItem(_ id: UUID) -> ActiveDownload? {
        active.first(where: { $0.id == id })
    }

    // MARK: - Chunked stream downloads (engine streams)

    private enum ChunkLeg { case single, pairVideo, pairAudio }

    /// State of one chunked leg. Reference type on purpose: the download
    /// loop, pause/cancel and the one-time URL refresh all mutate it.
    private final class ChunkedState {
        let itemID: UUID
        var url: URL
        let file: URL
        let leg: ChunkLeg
        var companion: URL? = nil
        var audioCompanionSize: Int64? = nil
        var userAgent: String? = nil
        var referer: String? = nil
        var cookieHeader: String? = nil
        var pageURL: URL? = nil
        var format: DownloadFormat = .video
        var downloaded: Int64 = 0
        var legTotal: Int64? = nil
        var estimateTotal: Int64? = nil
        var baseBytes: Int64 = 0
        var refreshes: Int = 0
        var stopped = false
        /// Bumped every time the loop is (re)started, so a superseded loop
        /// (pause → quick resume) can never write alongside its successor.
        var generation: Int = 0
        var task: Task<Void, Never>? = nil
        init(itemID: UUID, url: URL, file: URL, leg: ChunkLeg) {
            self.itemID = itemID
            self.url = url
            self.file = file
            self.leg = leg
        }
    }

    private var chunked: [UUID: ChunkedState] = [:]
    /// 2 MiB bounded ranges — the chunking the official player uses, and
    /// the only request shape googlevideo answers reliably.
    private static let chunkSize: Int64 = 2 * 1024 * 1024

    private func startChunkedLeg(item: ActiveDownload, url: URL, leg: ChunkLeg,
                                 baseBytes: Int64, estimateTotal: Int64?,
                                 companion: URL?, audioCompanionSize: Int64?) {
        let file = AppFiles.supportDir.appendingPathComponent("chunked-\(item.id.uuidString)-\(leg).part")
        try? FileManager.default.removeItem(at: file)
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let state = ChunkedState(itemID: item.id, url: url, file: file, leg: leg)
        state.companion = companion
        state.audioCompanionSize = audioCompanionSize
        state.userAgent = item.userAgent
        state.referer = item.referer
        state.cookieHeader = item.cookieHeader
        state.pageURL = item.pageURL
        state.format = item.format
        state.baseBytes = baseBytes
        state.estimateTotal = estimateTotal
        chunked[item.id] = state
        runChunkedLoop(id: item.id)
    }

    private func runChunkedLoop(id: UUID) {
        guard let state = chunked[id] else { return }
        state.generation += 1
        let generation = state.generation
        state.task = Task { [weak self] in
            guard let self, let current = self.chunked[id] else { return }
            await self.downloadChunks(id: id, state: current, generation: generation)
        }
    }

    /// Sequential bounded-range download of one leg. Every chunk carries
    /// the minting client's User-Agent; the total is learned from the
    /// first chunk's Content-Range. A refused URL (403) is re-resolved
    /// ONCE through the engine and the download resumes at the current
    /// offset with the fresh URL; a second refusal fails the item.
    private func downloadChunks(id: UUID, state: ChunkedState, generation: Int) async {
        // The queue item is appended on the main queue just before the leg
        // starts — give it a moment to land if it has not yet.
        var found = activeItem(id)
        for _ in 0..<20 where found == nil {
            try? await Task.sleep(nanoseconds: 50_000_000)
            found = activeItem(id)
        }
        guard let item = found else { return }

        let handle: FileHandle
        do {
            handle = try FileHandle(forWritingTo: state.file)
            try handle.seek(toOffset: UInt64(state.downloaded))
        } catch {
            failInQueue(item: item, reasonKey: "error_stream_failed")
            return
        }
        defer { try? handle.close() }

        var failures = 0
        while !state.stopped, state.generation == generation {
            if let total = state.legTotal, state.downloaded >= total { break }
            let start = state.downloaded
            var end = start + Self.chunkSize - 1
            if let total = state.legTotal { end = min(end, total - 1) }
            var request = URLRequest(url: state.url)
            request.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
            if let ua = state.userAgent { request.setValue(ua, forHTTPHeaderField: "User-Agent") }
            if let referer = state.referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
            if let cookie = state.cookieHeader { request.setValue(cookie, forHTTPHeaderField: "Cookie") }

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await streamSession.data(for: request)
            } catch {
                if state.stopped || state.generation != generation { return }
                failures += 1
                if failures > 2 {
                    failInQueue(item: item, reasonKey: "error_stream_failed")
                    return
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
                continue
            }
            if state.stopped || state.generation != generation { return }
            guard let http = response as? HTTPURLResponse else {
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            }
            failures = 0

            // An HTML answer to a stream request fails fast and honestly.
            if state.downloaded == 0, let mime = http.mimeType?.lowercased(),
               mime == "text/html" || mime == "application/xhtml+xml" {
                try? FileManager.default.removeItem(at: state.file)
                failInQueue(item: item, reasonKey: "error_html_page")
                return
            }

            switch http.statusCode {
            case 206:
                if let header = http.value(forHTTPHeaderField: "Content-Range"),
                   let total = Self.contentRangeTotal(header) {
                    state.legTotal = total
                    switch state.leg {
                    case .single: state.estimateTotal = total
                    case .pairAudio: state.estimateTotal = state.baseBytes + total
                    case .pairVideo: break // combined estimate already covers both legs
                    }
                }
                if data.isEmpty {
                    if let total = state.legTotal, state.downloaded >= total { break }
                    if await refreshChunkedURL(state: state) { continue }
                    failInQueue(item: item, reasonKey: "error_stream_failed")
                    return
                }
                handle.write(data)
                state.downloaded += Int64(data.count)
                if Int64(data.count) < end - start + 1 {
                    // A short read on a ranged request is the file's tail.
                    state.legTotal = state.downloaded
                    if state.leg == .single { state.estimateTotal = state.legTotal }
                    if state.leg == .pairAudio { state.estimateTotal = state.baseBytes + state.downloaded }
                }
                reportChunkedProgress(state: state)
            case 200:
                // The Range was ignored and the body is the whole file
                // (already fully buffered): restart the partial from it.
                try? handle.truncate(atOffset: 0)
                try? handle.seek(toOffset: 0)
                handle.write(data)
                state.downloaded = Int64(data.count)
                state.legTotal = state.downloaded
                reportChunkedProgress(state: state)
            case 403, 401, 410:
                if await refreshChunkedURL(state: state) { continue }
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            case 416:
                // Past the end: with bytes on disk this means the file is
                // complete (its size was an exact chunk multiple).
                if state.downloaded > 0 {
                    state.legTotal = state.downloaded
                } else {
                    failInQueue(item: item, reasonKey: "error_stream_failed")
                    return
                }
            default:
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            }
        }
        if state.stopped || state.generation != generation { return } // paused, cancelled or superseded
        chunked[id] = nil
        finishChunkedFile(state: state)
    }

    /// Re-resolves the same video once through the engine and swaps in the
    /// fresh stream URL for this leg (plus the fresh companion when this
    /// is the video leg), keeping every byte already downloaded.
    private func refreshChunkedURL(state: ChunkedState) async -> Bool {
        guard state.refreshes == 0, let pageURL = state.pageURL,
              YouTubeEngine.isYouTube(pageURL) else { return false }
        state.refreshes += 1
        guard let result = await YouTubeEngine().resolve(url: pageURL) else { return false }
        let fresh = result.candidates.first(where: { $0.audioCompanion != nil }) ?? result.candidates.first
        guard let fresh else { return false }
        switch state.leg {
        case .pairVideo:
            state.url = fresh.url
            if let comp = fresh.audioCompanion { state.companion = comp }
        case .pairAudio:
            guard let comp = fresh.audioCompanion else { return false }
            state.url = comp
        case .single:
            if state.format == .audioOnly, let comp = fresh.audioCompanion {
                state.url = comp
            } else {
                state.url = fresh.url
            }
        }
        if let ua = fresh.userAgent { state.userAgent = ua }
        return true
    }

    private func reportChunkedProgress(state: ChunkedState) {
        guard let total = state.estimateTotal, total > 0 else { return }
        let done = state.baseBytes + state.downloaded
        update(state.itemID) { $0.progress = min(Double(done) / Double(total), 1) }
    }

    /// Routes a finished chunked leg: pair legs are staged and remuxed,
    /// single files move into Downloads and finish exactly like background
    /// downloads (audio-only goes through the MP3 pipeline).
    private func finishChunkedFile(state: ChunkedState) {
        guard let item = activeItem(state.itemID) else { return }
        let file = state.file

        // The same integrity gate as background downloads.
        if Self.isHTMLPayload(response: nil, file: file) {
            try? FileManager.default.removeItem(at: file)
            failInQueue(item: item, reasonKey: "error_html_page")
            return
        }

        switch state.leg {
        case .pairVideo:
            guard let companion = state.companion,
                  let staged = stage(tempLocation: file, id: item.id, name: "video.mp4") else {
                try? FileManager.default.removeItem(at: file)
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            }
            var next = item
            next.audioCompanion = nil
            next.stagedFile = staged
            replace(next)
            startChunkedLeg(item: next, url: companion, leg: .pairAudio,
                            baseBytes: fileSize(staged),
                            estimateTotal: state.audioCompanionSize.map { fileSize(staged) + $0 },
                            companion: nil, audioCompanionSize: nil)
        case .pairAudio:
            guard let stagedVideo = item.stagedFile,
                  let stagedAudio = stage(tempLocation: file, id: item.id, name: "audio.m4a") else {
                try? FileManager.default.removeItem(at: file)
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            }
            remux(video: stagedVideo, audio: stagedAudio, title: item.title) { [weak self] merged in
                guard let self else { return }
                try? FileManager.default.removeItem(at: stagedVideo.deletingLastPathComponent())
                if let merged {
                    self.complete(item: item, entry: HistoryEntry(
                        title: item.title, sourceURL: item.sourceURL.absoluteString,
                        fileName: merged.lastPathComponent, kind: .video, status: .completed,
                        fileSize: self.fileSize(merged)))
                } else {
                    self.failInQueue(item: item, reasonKey: "error_stream_failed")
                }
            }
        case .single:
            // Engine singles are MP4 video or MP4 audio by construction;
            // the name comes from the content title, not the stream URL
            // (whose last path component is just "videoplayback").
            let ext = item.format == .audioOnly ? "m4a" : "mp4"
            let dest = AppFiles.uniqueURL(for: AppFiles.sanitized(item.title) + "." + ext)
            do {
                try FileManager.default.moveItem(at: file, to: dest)
            } catch {
                failInQueue(item: item, reasonKey: "error_stream_failed")
                return
            }
            if item.format == .audioOnly {
                finishAudioOnly(item: item, file: dest)
            } else {
                complete(item: item, entry: HistoryEntry(
                    title: item.title, sourceURL: item.sourceURL.absoluteString,
                    fileName: dest.lastPathComponent, kind: item.kind,
                    status: .completed, fileSize: fileSize(dest)))
            }
        }
    }

    /// The total from a Content-Range header ("bytes 0-2097151/12345678").
    private static func contentRangeTotal(_ header: String) -> Int64? {
        guard let slash = header.lastIndex(of: "/") else { return nil }
        return Int64(header[header.index(after: slash)...])
    }

    /// Remuxes a video-only and an audio-only file into a single standard
    /// MP4 in Downloads, on a background queue.
    private func remux(video: URL, audio: URL, title: String, completion: @escaping (URL?) -> Void) {
        let dest = AppFiles.uniqueURL(for: AppFiles.sanitized(title) + ".mp4")
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = Self.remuxPassthrough(video: video, audio: audio, output: dest)
            if !ok { try? FileManager.default.removeItem(at: dest) }
            DispatchQueue.main.async { completion(ok ? dest : nil) }
        }
    }

    /// AVAssetReader + AVAssetWriter passthrough: each file is read by its
    /// own reader (video track from the video file, audio track from the
    /// audio file, no output settings = samples pass through untouched)
    /// and both tracks are written into one MP4 with their timestamps
    /// preserved. This replaces the AVMutableComposition/AVAssetExportSession
    /// merge, which failed on-device against the fragmented-MP4 (DASH)
    /// files YouTube serves; a reader/writer transmux is the standard
    /// robust path for exactly those files. Runs synchronously — call it
    /// from a background queue.
    private static func remuxPassthrough(video: URL, audio: URL, output: URL) -> Bool {
        let videoAsset = AVURLAsset(url: video)
        let audioAsset = AVURLAsset(url: audio)
        guard let videoTrack = videoAsset.tracks(withMediaType: .video).first,
              let audioTrack = audioAsset.tracks(withMediaType: .audio).first,
              let videoReader = try? AVAssetReader(asset: videoAsset),
              let audioReader = try? AVAssetReader(asset: audioAsset),
              let writer = try? AVAssetWriter(outputURL: output, fileType: .mp4) else { return false }

        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: nil)
        let audioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
        videoOutput.alwaysCopiesSampleData = false
        audioOutput.alwaysCopiesSampleData = false
        guard videoReader.canAdd(videoOutput), audioReader.canAdd(audioOutput) else { return false }
        videoReader.add(videoOutput)
        audioReader.add(audioOutput)

        // In the current SDK, formatDescriptions bridges as [Any]; cast the
        // hints to CMFormatDescription explicitly.
        let videoHint = videoTrack.formatDescriptions.first.map { $0 as! CMFormatDescription }
        let audioHint = audioTrack.formatDescriptions.first.map { $0 as! CMFormatDescription }
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: nil,
                                            sourceFormatHint: videoHint)
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: nil,
                                            sourceFormatHint: audioHint)
        videoInput.expectsMediaDataInRealTime = false
        audioInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoInput), writer.canAdd(audioInput) else { return false }
        writer.add(videoInput)
        writer.add(audioInput)
        writer.shouldOptimizeForNetworkUse = true

        guard videoReader.startReading(), audioReader.startReading(), writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)

        let group = DispatchGroup()
        pump(reader: videoReader, output: videoOutput, input: videoInput, writer: writer,
             queueLabel: "jazb.remux.video", group: group)
        pump(reader: audioReader, output: audioOutput, input: audioInput, writer: writer,
             queueLabel: "jazb.remux.audio", group: group)
        group.wait()

        guard writer.status == .writing,
              videoReader.status == .completed, audioReader.status == .completed else {
            writer.cancelWriting()
            return false
        }
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        return writer.status == .completed
    }

    /// Copies samples from one reader output to one writer input until the
    /// reader is exhausted, then marks the input finished.
    private static func pump(reader: AVAssetReader, output: AVAssetReaderTrackOutput,
                             input: AVAssetWriterInput, writer: AVAssetWriter,
                             queueLabel: String, group: DispatchGroup) {
        group.enter()
        let queue = DispatchQueue(label: queueLabel)
        input.requestMediaDataWhenReady(on: queue) {
            while input.isReadyForMoreMediaData {
                if reader.status == .failed || writer.status == .failed {
                    input.markAsFinished()
                    group.leave()
                    return
                }
                guard let sample = output.copyNextSampleBuffer() else {
                    input.markAsFinished()
                    group.leave()
                    return
                }
                if !input.append(sample) {
                    input.markAsFinished()
                    group.leave()
                    return
                }
            }
        }
    }

    /// HLS asset finished downloading. Video: export a shareable MP4.
    /// Audio-only: export the audio to a staging M4A, then run the MP3
    /// pipeline on it; if MP3 fails the M4A itself is the (labelled) result.
    /// If export fails entirely, keep the asset for in-app playback.
    private func finishHLSDownload(id: UUID, location: URL) {
        guard let idx = active.firstIndex(where: { $0.id == id }) else { return }
        let item = active[idx]
        let asset = AVURLAsset(url: location)

        if item.format == .audioOnly {
            guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
                keepPlayableHLS(item: item, location: location)
                return
            }
            let staging = AppFiles.supportDir.appendingPathComponent("hls-audio-\(id.uuidString).m4a")
            export.outputURL = staging
            export.outputFileType = .m4a
            export.exportAsynchronously { [weak self] in
                guard let self else { return }
                guard export.status == .completed else {
                    self.keepPlayableHLS(item: item, location: location)
                    return
                }
                MP3Encoder.encodeMP3(from: staging, title: item.title) { mp3 in
                    if let mp3 {
                        try? FileManager.default.removeItem(at: staging)
                        self.complete(item: item, entry: HistoryEntry(
                            title: item.title, sourceURL: item.sourceURL.absoluteString,
                            fileName: mp3.lastPathComponent, kind: .audio, status: .completed,
                            fileSize: self.fileSize(mp3)))
                    } else {
                        let dest = AppFiles.uniqueURL(for: AppFiles.sanitized(item.title) + ".m4a")
                        try? FileManager.default.moveItem(at: staging, to: dest)
                        self.complete(item: item, entry: HistoryEntry(
                            title: item.title, sourceURL: item.sourceURL.absoluteString,
                            fileName: dest.lastPathComponent, kind: .audio, status: .completed,
                            fileSize: self.fileSize(dest), note: "note_mp3_fallback"))
                    }
                }
            }
            return
        }

        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            keepPlayableHLS(item: item, location: location)
            return
        }
        let dest = AppFiles.uniqueURL(for: AppFiles.sanitized(item.title) + ".mp4")
        export.outputURL = dest
        export.outputFileType = .mp4
        export.exportAsynchronously { [weak self] in
            guard let self else { return }
            if export.status == .completed {
                self.complete(item: item, entry: HistoryEntry(
                    title: item.title, sourceURL: item.sourceURL.absoluteString,
                    fileName: dest.lastPathComponent, kind: .video,
                    status: .completed, fileSize: self.fileSize(dest)))
            } else {
                self.keepPlayableHLS(item: item, location: location)
            }
        }
    }

    private func keepPlayableHLS(item: ActiveDownload, location: URL) {
        complete(item: item, entry: HistoryEntry(
            title: item.title, sourceURL: item.sourceURL.absoluteString,
            playablePath: location.path, kind: .video, status: .playableOnly,
            fileSize: fileSize(location), note: "note_playable_only"))
    }

    private func exportAudio(from file: URL, completion: @escaping (URL?) -> Void) {
        let asset = AVURLAsset(url: file)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            completion(nil)
            return
        }
        let stem = (file.lastPathComponent as NSString).deletingPathExtension
        let dest = AppFiles.uniqueURL(for: AppFiles.sanitized(stem) + ".m4a")
        export.outputURL = dest
        export.outputFileType = .m4a
        export.exportAsynchronously {
            completion(export.status == .completed ? dest : nil)
        }
    }

    private func complete(item: ActiveDownload, entry: HistoryEntry) {
        var entry = entry
        if entry.thumbnailURL == nil {
            entry.thumbnailURL = item.thumbnailURL?.absoluteString
        }
        DispatchQueue.main.async {
            self.active.removeAll { $0.id == item.id }
            self.historyStore?.add(entry)
        }
        fileTasks[item.id] = nil
        hlsTasks[item.id] = nil
        if entry.status == .completed || entry.status == .playableOnly {
            notifyCompletion(title: entry.title)
        }
    }

    private func fileSize(_ url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }

    // MARK: - Notifications

    static func requestNotificationAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notifyCompletion(title: String) {
        guard UserDefaults.standard.object(forKey: "jazb.notifications") == nil
                || UserDefaults.standard.bool(forKey: "jazb.notifications") else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                Self.requestNotificationAuthorization()
            }
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = L10n.string("notif_done_title", LanguageManager.current)
            content.body = title
            content.sound = .default
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}

// MARK: - File download delegate

extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = id(for: downloadTask) else { return }
        // The temp file is deleted when this method returns — move it now.
        finishFileDownload(id: id, tempLocation: location,
                           suggestedName: downloadTask.response?.suggestedFilename,
                           response: downloadTask.response)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = id(for: downloadTask), totalBytesExpectedToWrite > 0 else { return }
        let fraction = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        update(id) { $0.progress = fraction }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let id = id(for: task) else { return }
        if (error as NSError).code == NSURLErrorCancelled { return }
        if let idx = active.firstIndex(where: { $0.id == id }) {
            let item = active[idx]
            complete(item: item, entry: HistoryEntry(title: item.title, sourceURL: item.sourceURL.absoluteString,
                                                     kind: item.isHLS ? .manifest : item.kind,
                                                     status: .failed))
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            self.backgroundCompletionHandler?()
            self.backgroundCompletionHandler = nil
        }
    }
}

// MARK: - HLS download delegate

extension DownloadManager: AVAssetDownloadDelegate {
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = id(for: assetDownloadTask) else { return }
        hlsLocations[id] = location
        finishHLSDownload(id: id, location: location)
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask,
                    didLoad timeRange: CMTimeRange, totalTimeRangesLoaded loadedTimeRanges: [NSValue],
                    timeRangeExpectedToLoad: CMTimeRange, for mediaSelection: AVMediaSelection) {
        guard let id = id(for: assetDownloadTask) else { return }
        let loaded = loadedTimeRanges.reduce(0.0) { $0 + $1.timeRangeValue.duration.seconds }
        let expected = timeRangeExpectedToLoad.duration.seconds
        if expected > 0 {
            update(id) { $0.progress = min(loaded / expected, 1) }
        }
    }
}
