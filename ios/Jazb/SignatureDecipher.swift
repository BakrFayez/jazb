import Foundation
import JavaScriptCore

/// Best-effort deciphering of YouTube's `signatureCipher` in pure Swift,
/// using JavaScriptCore (a system framework — no external processes).
///
/// The cipher itself is a small JavaScript function inside the player's
/// base.js; this type fetches that file, extracts the function and its
/// helper object with pattern matching, and evaluates the extracted code —
/// never the whole player script. Any failure (changed player code,
/// extraction miss, JS error, timeout) returns nil and the caller declines
/// the format and falls back to the webview/browser path.
///
/// Deliberately NOT handled: the `n` URL parameter transform. URLs are used
/// as returned, which works but may be throttled by YouTube.
final class SignatureDecipher {
    private let decipherQueue = DispatchQueue(label: "dev.jazb.signature", qos: .userInitiated)
    private var cachedJSURL: URL?
    private var cachedProgram: String?

    /// Returns the deciphered signature for `s`, or nil when it can't be produced.
    func decipher(signature s: String, videoID: String) async -> String? {
        if let program = cachedProgram {
            return run(program: program, signature: s)
        }
        guard let jsURL = await playerJSURL(videoID: videoID),
              let baseJS = await fetchText(jsURL),
              let program = Self.extractProgram(from: baseJS) else { return nil }
        cachedJSURL = jsURL
        cachedProgram = program
        return run(program: program, signature: s)
    }

    // MARK: - Player script location

    private func playerJSURL(videoID: String) async -> URL? {
        if let cachedJSURL { return cachedJSURL }
        guard let embed = URL(string: "https://www.youtube.com/embed/\(videoID)") else { return nil }
        var request = URLRequest(url: embed)
        request.setValue(Resolver.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let html = String(data: data, encoding: .utf8) else { return nil }
        // "jsUrl":"/s/player/<hash>/player_ias.vflset/en_US/base.js"
        let pattern = #""jsUrl"\s*:\s*"([^"]+base\.js)""#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let m = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let r = Range(m.range(at: 1), in: html) else { return nil }
        let path = String(html[r])
        if path.hasPrefix("/") { return URL(string: "https://www.youtube.com" + path) }
        return URL(string: path)
    }

    private func fetchText(_ url: URL) async -> String? {
        var request = URLRequest(url: url)
        request.setValue(Resolver.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Extraction

    /// Builds a tiny standalone JS program: helper object + cipher function,
    /// ending with the function bound to `__jazbSig`.
    static func extractProgram(from baseJS: String) -> String? {
        // NAME=function(a){a=a.split("");....;return a.join("")}
        let fnPattern = #"([A-Za-z0-9_$]+)=function\(a\)\{a=a\.split\(""\);(.+?)return a\.join\(""\)\}"#
        guard let fnRegex = try? NSRegularExpression(pattern: fnPattern, options: [.dotMatchesLineSeparators]),
              let m = fnRegex.firstMatch(in: baseJS, range: NSRange(baseJS.startIndex..., in: baseJS)),
              m.numberOfRanges >= 3,
              let nameRange = Range(m.range(at: 1), in: baseJS),
              let bodyRange = Range(m.range(at: 2), in: baseJS) else { return nil }
        let fnName = String(baseJS[nameRange])
        let body = String(baseJS[bodyRange])

        // The body's first call is <OBJ>.<method>(...) — find that helper object.
        guard let objRegex = try? NSRegularExpression(pattern: #"([A-Za-z0-9_$]+)\.[A-Za-z0-9_$]+\("#),
              let om = objRegex.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)),
              let objRange = Range(om.range(at: 1), in: body) else { return nil }
        let objName = String(body[objRange])
        let objPattern = #"var "# + NSRegularExpression.escapedPattern(for: objName) + #"=(\{.+?\});"#
        guard let objRegex2 = try? NSRegularExpression(pattern: objPattern, options: [.dotMatchesLineSeparators]),
              let vm = objRegex2.firstMatch(in: baseJS, range: NSRange(baseJS.startIndex..., in: baseJS)),
              let objBodyRange = Range(vm.range(at: 1), in: baseJS) else { return nil }
        let objBody = String(baseJS[objBodyRange])

        return """
        var \(objName)=\(objBody);
        var \(fnName)=function(a){a=a.split("");\(body)return a.join("")};
        __jazbSig = \(fnName);
        """
    }

    // MARK: - Evaluation

    private func run(program: String, signature: String) -> String? {
        let semaphore = DispatchSemaphore(value: 0)
        var result: String?
        decipherQueue.async {
            defer { semaphore.signal() }
            guard let context = JSContext() else { return }
            context.exceptionHandler = { _, _ in }
            context.evaluateScript(program)
            guard let fn = context.objectForKeyedSubscript("__jazbSig"), !fn.isUndefined else { return }
            let out = fn.call(withArguments: [signature])
            result = out?.toString()
        }
        if semaphore.wait(timeout: .now() + 15) == .timedOut { return nil }
        guard let result, !result.isEmpty, result != "undefined" else { return nil }
        return result
    }
}
