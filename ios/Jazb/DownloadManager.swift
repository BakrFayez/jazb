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
    /// Adaptive pair: the first leg's file, staged outside Downloads until the merge.
    var stagedFile: URL? = nil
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
/// - Adaptive YouTube pairs (video-only + audio-only streams) are downloaded
///   as two legs of one queue item and merged into a single MP4 with
///   AVMutableComposition / AVAssetExportSession.
/// Completion notifications honour the Settings toggle (default ON).
final class DownloadManager: NSObject, ObservableObject {
    static let shared = DownloadManager()

    @Published private(set) var active: [ActiveDownload] = []

    var historyStore: HistoryStore?
    var backgroundCompletionHandler: (() -> Void)?

    private var fileSession: URLSession!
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
        // stream is downloaded; for "Video" both legs are fetched and merged.
        var working = candidate
        var companion: URL? = nil
        if let comp = candidate.audioCompanion {
            if format == .audioOnly {
                working = StreamCandidate(url: comp, kind: .audio, label: candidate.label,
                                          priority: candidate.priority, referer: candidate.referer)
            } else {
                companion = comp
            }
        }
        var request = URLRequest(url: working.url)
        request.setValue(Resolver.userAgent, forHTTPHeaderField: "User-Agent")
        if let referer = working.referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        if let cookie = working.cookieHeader { request.setValue(cookie, forHTTPHeaderField: "Cookie") }

        var item = ActiveDownload(title: displayTitle, sourceURL: working.url, format: format, isHLS: false)
        item.audioCompanion = companion
        item.thumbnailURL = candidate.thumbnailURL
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
        hlsTasks[item.id] = task
        DispatchQueue.main.async { self.active.append(item) }
        task.resume()
    }

    // MARK: - Pause / resume / cancel

    func pause(_ item: ActiveDownload) {
        if item.isHLS {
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
        if item.isHLS {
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
            let candidate = StreamCandidate(url: item.sourceURL, kind: Resolver.kind(for: item.sourceURL), label: item.title)
            remove(item)
            start(candidate: candidate, title: item.title, format: item.format)
        }
    }

    func cancel(_ item: ActiveDownload) {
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
                let item = ActiveDownload(title: title, sourceURL: url, format: format, isHLS: false)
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
                complete(item: item, entry: HistoryEntry(title: item.title, sourceURL: item.sourceURL.absoluteString,
                                                         kind: .video, status: .failed))
                return
            }
            item.audioCompanion = nil
            item.stagedFile = staged
            item.progress = 0.5
            replace(item)
            var request = URLRequest(url: companion)
            request.setValue(Resolver.userAgent, forHTTPHeaderField: "User-Agent")
            let task = fileSession.downloadTask(with: request)
            fileTasks[item.id] = task
            task.resume()
            return
        }

        // Pair, audio leg finished: merge with the staged video.
        if item.format == .video, let stagedVideo = item.stagedFile {
            item.stagedFile = nil
            replace(item)
            guard let stagedAudio = stage(tempLocation: tempLocation, id: item.id, name: "audio.m4a") else {
                finishPairVideoOnly(item: item, video: stagedVideo)
                return
            }
            merge(video: stagedVideo, audio: stagedAudio, title: item.title) { [weak self] merged in
                guard let self else { return }
                try? FileManager.default.removeItem(at: stagedAudio)
                if let merged {
                    try? FileManager.default.removeItem(at: stagedVideo)
                    self.complete(item: item, entry: HistoryEntry(
                        title: item.title, sourceURL: item.sourceURL.absoluteString,
                        fileName: merged.lastPathComponent, kind: .video, status: .completed,
                        fileSize: self.fileSize(merged)))
                } else {
                    self.finishPairVideoOnly(item: item, video: stagedVideo)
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
                                                     kind: Resolver.kind(for: item.sourceURL), status: .failed))
            return
        }
        if item.format == .audioOnly {
            finishAudioOnly(item: item, file: dest)
        } else {
            complete(item: item, entry: HistoryEntry(
                title: item.title, sourceURL: item.sourceURL.absoluteString,
                fileName: dest.lastPathComponent, kind: Resolver.kind(for: item.sourceURL),
                status: .completed, fileSize: fileSize(dest)))
        }
    }

    /// Merge fallback: keep the video on its own, honestly labelled.
    private func finishPairVideoOnly(item: ActiveDownload, video: URL) {
        let dest = AppFiles.uniqueURL(for: AppFiles.sanitized(item.title) + ".mp4")
        try? FileManager.default.moveItem(at: video, to: dest)
        complete(item: item, entry: HistoryEntry(
            title: item.title, sourceURL: item.sourceURL.absoluteString,
            fileName: dest.lastPathComponent, kind: .video, status: .completed,
            fileSize: fileSize(dest), note: "note_merge_failed"))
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
                                fileName: file.lastPathComponent, kind: Resolver.kind(for: item.sourceURL),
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

    /// Merges a video-only and an audio-only file into a single MP4 in Downloads.
    private func merge(video: URL, audio: URL, title: String, completion: @escaping (URL?) -> Void) {
        let videoAsset = AVURLAsset(url: video)
        let audioAsset = AVURLAsset(url: audio)
        Task {
            do {
                guard let videoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
                      let audioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first else {
                    completion(nil)
                    return
                }
                let composition = AVMutableComposition()
                let compVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
                let compAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                try compVideo?.insertTimeRange(CMTimeRange(start: .zero, duration: videoAsset.duration),
                                               of: videoTrack, at: .zero)
                try compAudio?.insertTimeRange(CMTimeRange(start: .zero, duration: audioAsset.duration),
                                               of: audioTrack, at: .zero)
                guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
                    completion(nil)
                    return
                }
                let dest = AppFiles.uniqueURL(for: AppFiles.sanitized(title) + ".mp4")
                export.outputURL = dest
                export.outputFileType = .mp4
                export.exportAsynchronously {
                    completion(export.status == .completed ? dest : nil)
                }
            } catch {
                completion(nil)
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
                                                     kind: item.isHLS ? .manifest : Resolver.kind(for: item.sourceURL),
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
