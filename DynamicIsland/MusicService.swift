import AppKit
import Foundation

struct MusicInfo {
    var app = ""            // "Spotify" | "Music" | "YouTube Music"
    var playing = false
    var title = ""
    var artist = ""
    var album = ""
    var position = 0.0
    var duration = 0.0
    var artURL = ""         // https-ссылка или data: URL
    var artData: Data? = nil
    var id = ""
}

enum QueryResult {
    case off, stopped, denied, jsOff
    case ok(MusicInfo)
    var info: MusicInfo? { if case .ok(let i) = self { return i } else { return nil } }
}

struct OSAFailure: Error { let message: String }

/// Запуск AppleScript через osascript (в фоне, с таймаутом) — как в оригинале.
func runOSA(_ script: String, timeout: TimeInterval = 4) async throws -> String {
    try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
        DispatchQueue.global(qos: .utility).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            let out = Pipe()
            let err = Pipe()
            p.standardOutput = out
            p.standardError = err
            do { try p.run() } catch {
                cont.resume(throwing: OSAFailure(message: error.localizedDescription))
                return
            }
            let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
            let outData = out.fileHandleForReading.readDataToEndOfFile()
            let errData = err.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            killer.cancel()
            if p.terminationStatus == 0 {
                cont.resume(returning: String(decoding: outData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
            } else {
                cont.resume(throwing: OSAFailure(message: String(decoding: errData, as: UTF8.self)))
            }
        }
    }
}

final class MusicService {
    /// (payload для JS, информация о треке для виджетов)
    var onUpdate: (([String: Any], MusicInfo?) -> Void)?

    var last: [String: Any] = ["status": "none"]
    private var task: Task<Void, Never>?
    private var source = "auto"
    private var lastApp: String?
    private var lastBrowser: String?
    private var busy = false
    private var artID: String?
    private var artDataURL = ""
    private var artRaw: Data?

    private let sep = "\u{1F}"

    private struct Browser { let name: String; let bundleID: String; let safari: Bool }
    private let browsers = [
        Browser(name: "Google Chrome", bundleID: "com.google.Chrome", safari: false),
        Browser(name: "Brave Browser", bundleID: "com.brave.Browser", safari: false),
        Browser(name: "Microsoft Edge", bundleID: "com.microsoft.edgemac", safari: false),
        Browser(name: "Arc", bundleID: "company.thebrowser.Browser", safari: false),
        Browser(name: "Chromium", bundleID: "org.chromium.Chromium", safari: false),
        Browser(name: "Safari", bundleID: "com.apple.Safari", safari: true),
    ]

    // MARK: lifecycle

    func start(source: String) {
        stop()
        self.source = source
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.pollOnce()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    // MARK: Spotify / Music

    private func statusScript(_ app: String) -> String {
        let spotify = app == "Spotify"
        let idKey = spotify ? "id of t" : "database ID of t"
        let dur = spotify ? "(duration of t) / 1000" : "duration of t"
        let art = spotify ? "artwork url of t" : "\"\""
        return """
        set sep to (ASCII character 31)
        if application "\(app)" is running then
          tell application "\(app)"
            try
              set st to (player state as text)
              if st is "stopped" then return "stopped"
              set t to current track
              set pos to player position
              return st & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & pos & sep & (\(dur)) & sep & (\(art)) & sep & (\(idKey))
            on error
              return "stopped"
            end try
          end tell
        else
          return "off"
        end if
        """
    }

    private func num(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private func queryApp(_ app: String) async -> QueryResult {
        do {
            let out = try await runOSA(statusScript(app))
            if out == "off" { return .off }
            if out == "stopped" || out.isEmpty { return .stopped }
            let p = out.components(separatedBy: sep)
            guard p.count >= 8 else { return .stopped }
            var i = MusicInfo()
            i.app = app
            i.playing = p[0].lowercased().contains("play")
            i.title = p[1]; i.artist = p[2]; i.album = p[3]
            i.position = num(p[4]); i.duration = num(p[5])
            i.artURL = p[6] == "missing value" ? "" : p[6]
            i.id = p[7]
            return .ok(i)
        } catch let e as OSAFailure {
            if e.message.contains("-1743") || e.message.lowercased().contains("not authori") { return .denied }
            return .off
        } catch {
            return .off
        }
    }

    private func mimeType(_ d: Data) -> String {
        let b = [UInt8](d.prefix(4))
        if b.count >= 2 && b[0] == 0xFF && b[1] == 0xD8 { return "image/jpeg" }
        if b.count >= 4 && b[0] == 0x89 && b[1] == 0x50 { return "image/png" }
        if b.count >= 3 && b[0] == 0x47 && b[1] == 0x49 { return "image/gif" }
        return "image/tiff"
    }

    /// Обложка трека из приложения «Музыка» (data: URL + сырые данные для виджетов).
    private func fetchMusicArtwork(id: String) async -> (String, Data?) {
        if artID == id { return (artDataURL, artRaw) }
        artID = id; artDataURL = ""; artRaw = nil
        let file = NSTemporaryDirectory() + "dynamic-island-art-\(ProcessInfo.processInfo.processIdentifier).img"
        let script = """
        tell application "Music"
          try
            set d to raw data of artwork 1 of current track
            set fh to open for access (POSIX file "\(file)") with write permission
            set eof of fh to 0
            write d to fh
            close access fh
            return "ok"
          on error
            try
              close access (POSIX file "\(file)")
            end try
            return "none"
          end try
        end tell
        """
        if let r = try? await runOSA(script, timeout: 6), r == "ok",
           let data = try? Data(contentsOf: URL(fileURLWithPath: file)), !data.isEmpty, artID == id {
            artRaw = data
            artDataURL = "data:\(mimeType(data));base64,\(data.base64EncodedString())"
        }
        try? FileManager.default.removeItem(atPath: file)
        return (artDataURL, artRaw)
    }

    // MARK: Веб-плееры в браузере (YouTube Music, YouTube, Spotify Web, SoundCloud, Яндекс Музыка и др.)

    private let webHosts = ["music.youtube.com", "youtube.com", "open.spotify.com", "soundcloud.com", "music.yandex",
                            "vk.com", "vkvideo.ru", "music.apple.com", "deezer.com", "tidal.com", "bandcamp.com", "zvuk.com"]

    private func webAppName(_ url: String) -> String {
        let map: [(String, String)] = [
            ("music.youtube.com", "YouTube Music"), ("youtube.com", "YouTube"), ("open.spotify.com", "Spotify Web"),
            ("soundcloud.com", "SoundCloud"), ("music.yandex", "Яндекс Музыка"), ("vk.com", "VK"), ("vkvideo.ru", "VK"),
            ("music.apple.com", "Apple Music Web"), ("deezer.com", "Deezer"), ("tidal.com", "Tidal"),
            ("bandcamp.com", "Bandcamp"), ("zvuk.com", "Звук"),
        ]
        for (h, n) in map where url.contains(h) { return n }
        return "Web"
    }

    /// JS для страницы плеера: Media Session + <video>/<audio>. Без обратных слэшей и двойных кавычек.
    private let webReadJS = #"(function(){try{var ms=navigator.mediaSession&&navigator.mediaSession.metadata;var els=[].slice.call(document.querySelectorAll('video,audio'));var v=els.filter(function(e){return !e.paused&&!e.ended;})[0]||els.filter(function(e){return isFinite(e.duration)&&e.duration>0;})[0]||els[0]||null;var bar=document.querySelector('ytmusic-player-bar');var te=bar?bar.querySelector('.title'):null;var t=ms&&ms.title?ms.title:(te?te.textContent:'');var a=ms?ms.artist:'';var al=ms?ms.album:'';if(!a&&bar){var by=bar.querySelector('.byline');if(by){var parts=by.textContent.split(' '+String.fromCharCode(8226)+' ');a=parts[0]||'';al=al||parts[1]||'';}}var art='';if(ms&&ms.artwork&&ms.artwork.length){art=ms.artwork[ms.artwork.length-1].src;}else{var im=document.querySelector('ytmusic-player-bar img');if(im){art=im.src;}}if(!t){return 'none';}return JSON.stringify({title:t,artist:a||'',album:al||'',art:art||'',pos:v?v.currentTime:0,dur:(v&&isFinite(v.duration))?v.duration:0,playing:v?!v.paused:false,id:location.href});}catch(e){return 'err';}})()"#

    /// Скрипт обхода вкладок. `exact` — точный URL вкладки (для команд), иначе вкладки с подходящими сайтами.
    /// Возвращает результаты всех подходящих вкладок, разделённые символом 30 (или "jsoff").
    private func browserScript(_ b: Browser, js: String, exact: String? = nil) -> String {
        func q(_ x: String) -> String { x.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let call = b.safari ? "(do JavaScript \"\(q(js))\" in t)" : "(execute t javascript \"\(q(js))\")"
        let hostList = webHosts.map { "\"\($0)\"" }.joined(separator: ", ")
        let cond = exact != nil ? "u is \"\(q(exact!))\"" : "hit"
        return """
        tell application "\(b.name)"
          set hosts to {\(hostList)}
          set rs to (ASCII character 30)
          set out to ""
          repeat with w in windows
            repeat with t in tabs of w
              try
                set u to (URL of t) as text
                set hit to false
                repeat with h in hosts
                  if u contains (h as text) then set hit to true
                end repeat
                if \(cond) then
                  try
                    set out to out & \(call) & rs
                  on error errMsg
                    if errMsg contains "Apple Events" then set out to out & "jsoff" & rs
                  end try
                end if
              end try
            end repeat
          end repeat
          return out
        end tell
        """
    }

    @MainActor private func runningBrowsers() -> [Browser] {
        let ids = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        var list = browsers.filter { ids.contains($0.bundleID) }
        if let lb = lastBrowser, let i = list.firstIndex(where: { $0.name == lb }) {
            list.insert(list.remove(at: i), at: 0)
        }
        return list
    }

    private func queryWeb() async -> QueryResult {
        let running = await MainActor.run { self.runningBrowsers() }
        if running.isEmpty { return .off }
        var sawJsOff = false
        var sawDenied = false
        var fallback: MusicInfo?
        for b in running {
            do {
                let out = try await runOSA(browserScript(b, js: webReadJS), timeout: 6)
                for rec in out.components(separatedBy: "\u{1E}") {
                    if rec == "jsoff" { sawJsOff = true; continue }
                    if rec.isEmpty || rec == "none" || rec == "err" { continue }
                    guard let data = rec.data(using: .utf8),
                          let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
                    var i = MusicInfo()
                    i.id = o["id"] as? String ?? ""
                    i.app = webAppName(i.id)
                    i.title = o["title"] as? String ?? ""
                    i.artist = o["artist"] as? String ?? ""
                    i.album = o["album"] as? String ?? ""
                    i.artURL = o["art"] as? String ?? ""
                    i.position = (o["pos"] as? NSNumber)?.doubleValue ?? 0
                    i.duration = (o["dur"] as? NSNumber)?.doubleValue ?? 0
                    i.playing = (o["playing"] as? NSNumber)?.boolValue ?? false
                    lastBrowser = b.name
                    if i.playing { return .ok(i) }
                    if fallback == nil { fallback = i }
                }
            } catch let e as OSAFailure {
                if e.message.contains("-1743") || e.message.lowercased().contains("not authori") { sawDenied = true }
                else if e.message.contains("Apple Events") { sawJsOff = true }
            } catch { continue }
        }
        if let f = fallback { return .ok(f) }
        if sawDenied { return .denied }
        if sawJsOff { return .jsOff }
        return .off
    }

    // MARK: poll

    private func pollOnce() async {
        if busy { return }
        busy = true
        defer { busy = false }

        let apps: [String]
        switch source {
        case "spotify": apps = ["Spotify"]
        case "music": apps = ["Music"]
        case "ytmusic": apps = []
        default: apps = ["Spotify", "Music"]
        }

        var results: [QueryResult] = []
        for a in apps { results.append(await queryApp(a)) }
        var oks = results.compactMap { $0.info }

        if source == "ytmusic" || (source == "auto" && !oks.contains(where: { $0.playing })) {
            let r = await queryWeb()
            results.append(r)
            if let i = r.info { oks.append(i) }
        }

        var payload: [String: Any]
        var info: MusicInfo?
        let nowMs = Date().timeIntervalSince1970 * 1000

        if let pick = oks.first(where: { $0.playing }) ?? oks.first(where: { $0.app == lastApp }) ?? oks.first {
            lastApp = pick.app
            var art = pick.artURL
            var raw = pick.artData
            if pick.app == "Music", !pick.id.isEmpty {
                let r = await fetchMusicArtwork(id: pick.id)
                art = r.0; raw = r.1
            }
            var p = pick
            p.artURL = art
            p.artData = raw
            info = p
            payload = [
                "status": "ok", "app": p.app, "state": p.playing ? "playing" : "paused",
                "title": p.title, "artist": p.artist, "album": p.album,
                "position": p.position, "duration": p.duration, "art": art, "id": p.id, "ts": nowMs,
            ]
        } else if results.contains(where: { if case .denied = $0 { return true } else { return false } }) {
            payload = ["status": "denied", "ts": nowMs]
        } else if results.contains(where: { if case .jsOff = $0 { return true } else { return false } }) {
            payload = ["status": "jsoff", "ts": nowMs]
        } else {
            payload = ["status": "none", "ts": nowMs]
        }

        last = payload
        let finalPayload = payload
        let finalInfo = info
        await MainActor.run { self.onUpdate?(finalPayload, finalInfo) }
    }

    // MARK: управление

    func command(_ cmd: String, value: Any?) {
        guard let app = last["app"] as? String else { return }
        let seconds = max(0, (value as? NSNumber)?.doubleValue ?? 0)

        Task { [weak self] in
            guard let self = self else { return }
            if app != "Spotify" && app != "Music" {
                let q = "var q=function(s){return document.querySelector(s);};"
                let js: String
                switch cmd {
                case "playpause":
                    js = "(function(){" + q + "var b=q('ytmusic-player-bar #play-pause-button')||q('[data-testid=control-button-playpause]')||q('.playControls__play');if(b){b.click();return 'ok';}var els=[].slice.call(document.querySelectorAll('video,audio'));var v=els.filter(function(e){return !e.paused;})[0]||els[0];if(v){if(v.paused){v.play();}else{v.pause();}}return 'ok';})()"
                case "next":
                    js = "(function(){" + q + "var b=q('ytmusic-player-bar .next-button')||q('[data-testid=control-button-skip-forward]')||q('.playControls__next')||q('.ytp-next-button');if(b){b.click();}return 'ok';})()"
                case "prev":
                    js = "(function(){" + q + "var b=q('ytmusic-player-bar .previous-button')||q('[data-testid=control-button-skip-back]')||q('.playControls__prev')||q('.ytp-prev-button');if(b){b.click();}return 'ok';})()"
                case "seek":
                    js = "(function(){var els=[].slice.call(document.querySelectorAll('video,audio'));var v=els.filter(function(e){return !e.paused;})[0]||els[0];if(v){v.currentTime=\(seconds);}return 'ok';})()"
                default: return
                }
                let tabURL = self.last["id"] as? String
                let running = await MainActor.run { self.runningBrowsers() }
                if let b = running.first(where: { $0.name == self.lastBrowser }) ?? running.first {
                    _ = try? await runOSA(self.browserScript(b, js: js, exact: tabURL), timeout: 5)
                }
            } else if app == "Spotify" || app == "Music" {
                let script: String
                switch cmd {
                case "playpause": script = "tell application \"\(app)\" to playpause"
                case "next": script = "tell application \"\(app)\" to next track"
                case "prev": script = "tell application \"\(app)\" to previous track"
                case "seek": script = "tell application \"\(app)\" to set player position to \(seconds)"
                default: return
                }
                _ = try? await runOSA(script)
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
            await self.pollOnce()
        }
    }
}
