import Foundation
import AVFoundation

/// Real MP3 encoding on iOS — no external processes, no yt-dlp/FFmpeg.
/// The app bundles **libmp3lame** (LAME 3.100, LGPL) as a static library
/// (built by CI from the pinned source; see ios/README.md). Pipeline:
///
///   source file ──AVAssetReader──▶ 16-bit LPCM ──lame_encode_buffer_interleaved──▶ .mp3
///
/// Output: 192 kbps CBR, LAME quality preset 2 (standard "high" preset path),
/// with a hand-written ID3v2.3 title tag. Encoding runs on a background queue.
///
/// Honest scope: AVFoundation must be able to *decode* the source's audio.
/// MP4/AAC and other AVFoundation formats work; Opus/WebM audio cannot be
/// decoded by AVFoundation, so encoding those returns nil and the caller
/// falls back (M4A export, then keeping the original file) with the history
/// entry labelled accordingly.
enum MP3Encoder {
    static let bitrateKbps = 192

    /// The bundled encoder's version string, e.g. "3.100" — proof at runtime
    /// that libmp3lame is really linked in.
    static var lameVersion: String {
        String(cString: get_lame_version())
    }

    /// Encodes the audio track of `source` to a real .mp3 in Documents/Downloads.
    /// Calls completion on the main queue with the produced file, or nil on any failure.
    static func encodeMP3(from source: URL, title: String, completion: @escaping (URL?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = encode(source: source, title: title)
            DispatchQueue.main.async { completion(result) }
        }
    }

    private static func encode(source: URL, title: String) -> URL? {
        let asset = AVURLAsset(url: source)
        guard let track = asset.tracks(withMediaType: .audio).first else { return nil }

        // Stream basic description of the source audio (rate + channels).
        var sampleRate = 44100
        var channels = 2
        if let desc = track.formatDescriptions.first,
           let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc as! CMAudioFormatDescription) {
            if asbd.pointee.mSampleRate > 0 { sampleRate = Int(asbd.pointee.mSampleRate) }
            if asbd.pointee.mChannelsPerFrame > 0 { channels = min(Int(asbd.pointee.mChannelsPerFrame), 2) }
        }

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVNumberOfChannelsKey: channels,
            AVSampleRateKey: sampleRate
        ]
        guard let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return nil }
        reader.add(output)

        // --- LAME setup -----------------------------------------------------
        guard let lame = lame_init() else { return nil }
        defer { lame_close(lame) }
        lame_set_in_samplerate(lame, Int32(sampleRate))
        lame_set_num_channels(lame, Int32(channels))
        lame_set_brate(lame, Int32(bitrateKbps))
        let mode = MPEG_mode(rawValue: channels == 1 ? 3 : 1)! // 3 = MONO, 1 = JOINT_STEREO (lame.h)
        lame_set_mode(lame, mode)
        lame_set_quality(lame, 2)   // standard high-quality preset path
        lame_set_VBR(lame, vbr_mode(rawValue: 0)!) // 0 = vbr_off // CBR 192 — predictable size/quality
        guard lame_init_params(lame) == 0 else { return nil }

        // --- Output file ----------------------------------------------------
        let stem = AppFiles.sanitized((source.lastPathComponent as NSString).deletingPathExtension)
        let dest = AppFiles.uniqueURL(for: (stem.isEmpty ? "Jazb" : stem) + ".mp3")
        FileManager.default.createFile(atPath: dest.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: dest) else { return nil }
        defer { try? handle.close() }

        // ID3v2.3 title tag, written before the frames.
        handle.write(id3v2Tag(title: title))

        guard reader.startReading() else {
            try? FileManager.default.removeItem(at: dest)
            return nil
        }

        // --- Decode → encode loop -------------------------------------------
        var mp3Buffer = [UInt8](repeating: 0, count: 8192 * 4)
        var ok = true
        while reader.status == .reading {
            guard let sample = output.copyNextSampleBuffer(),
                  let block = CMSampleBufferGetDataBuffer(sample) else { break }
            let length = CMBlockBufferGetDataLength(block)
            if length == 0 { continue }
            var bytes = [UInt8](repeating: 0, count: length)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: &bytes)
            let totalSamples = length / MemoryLayout<Int16>.size
            let perChannel = totalSamples / channels
            if perChannel == 0 { continue }
            let needed = Int(Double(perChannel) * 1.25) + 7200
            if mp3Buffer.count < needed { mp3Buffer = [UInt8](repeating: 0, count: needed) }
            let written = bytes.withUnsafeMutableBytes { raw -> Int32 in
                let pcm = raw.bindMemory(to: Int16.self)
                return lame_encode_buffer_interleaved(
                    lame, pcm.baseAddress, Int32(perChannel),
                    &mp3Buffer, Int32(mp3Buffer.count))
            }
            if written < 0 { ok = false; break }
            if written > 0 { handle.write(Data(mp3Buffer.prefix(Int(written)))) }
        }
        if reader.status == .failed { ok = false }

        if ok {
            let flushed = lame_encode_flush(lame, &mp3Buffer, Int32(mp3Buffer.count))
            if flushed > 0 { handle.write(Data(mp3Buffer.prefix(Int(flushed)))) }
        }

        guard ok, fileSize(dest) > 0 else {
            try? FileManager.default.removeItem(at: dest)
            return nil
        }
        return dest
    }

    private static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    /// Minimal ID3v2.3 tag with a single TIT2 (title) frame, UTF-16 encoded.
    private static func id3v2Tag(title: String) -> Data {
        var payload = Data()
        payload.append(0x01)                    // encoding: UTF-16 with BOM
        payload.append(contentsOf: [0xFF, 0xFE]) // BOM, little-endian
        payload.append(title.data(using: .utf16LittleEndian) ?? Data())
        var frame = Data()
        frame.append(contentsOf: [0x54, 0x49, 0x54, 0x32]) // "TIT2"
        let size = payload.count
        frame.append(contentsOf: [UInt8((size >> 24) & 0xFF), UInt8((size >> 16) & 0xFF),
                                  UInt8((size >> 8) & 0xFF), UInt8(size & 0xFF)])
        frame.append(contentsOf: [0x00, 0x00])  // frame flags
        frame.append(payload)
        var tag = Data()
        tag.append(contentsOf: [0x49, 0x44, 0x33]) // "ID3"
        tag.append(contentsOf: [0x03, 0x00])       // version 2.3
        tag.append(0x00)                            // flags
        let total = frame.count                     // syncsafe size
        tag.append(contentsOf: [UInt8((total >> 21) & 0x7F), UInt8((total >> 14) & 0x7F),
                                UInt8((total >> 7) & 0x7F), UInt8(total & 0x7F)])
        tag.append(frame)
        return tag
    }
}
