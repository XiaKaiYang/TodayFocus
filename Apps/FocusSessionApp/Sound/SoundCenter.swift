import AVFoundation
import Foundation

@MainActor
final class SoundCenter: NSObject, ObservableObject, SoundEffectPlaying, AVAudioPlayerDelegate {
    private var loopPlayer: AVAudioPlayer?
    private var oneShotPlayers: [AVAudioPlayer] = []
    private var previewPlayer: AVAudioPlayer?

    @Published private(set) var previewingAssetName: String?

    func play(_ request: SoundPlaybackRequest) {
        guard let url = Self.audioFileURL(named: request.assetName) else {
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.volume = Float(request.volume)
            player.prepareToPlay()
            player.play()
            oneShotPlayers.append(player)
        } catch {
            return
        }
    }

    func startLoop(named assetName: String, volume: Double) {
        stopPreview()

        guard let url = Self.audioFileURL(named: assetName) else {
            stopLoop()
            return
        }

        if loopPlayer?.url == url {
            loopPlayer?.volume = Float(min(max(volume, 0), 1))
            if loopPlayer?.isPlaying == false {
                loopPlayer?.play()
            }
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.volume = Float(min(max(volume, 0), 1))
            player.prepareToPlay()
            player.play()
            loopPlayer = player
        } catch {
            loopPlayer = nil
        }
    }

    func stopLoop() {
        loopPlayer?.stop()
        loopPlayer = nil
    }

    func pauseLoop() {
        loopPlayer?.pause()
    }

    func resumeLoop() {
        if loopPlayer?.isPlaying == false {
            loopPlayer?.play()
        }
    }

    // MARK: - Preview / Audition Support

    func startPreview(named assetName: String, volume: Double, isLoop: Bool) {
        previewPlayer?.stop()
        previewPlayer = nil

        guard let url = Self.audioFileURL(named: assetName) else {
            previewingAssetName = nil
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.numberOfLoops = isLoop ? -1 : 0
            player.volume = Float(min(max(volume, 0), 1))
            player.prepareToPlay()
            player.play()
            previewPlayer = player
            previewingAssetName = assetName
        } catch {
            previewPlayer = nil
            previewingAssetName = nil
        }
    }

    func stopPreview() {
        previewPlayer?.stop()
        previewPlayer = nil
        previewingAssetName = nil
    }

    func isPreviewing(assetName: String) -> Bool {
        previewingAssetName == assetName
    }

    func updatePreviewVolume(_ volume: Double) {
        previewPlayer?.volume = Float(min(max(volume, 0), 1))
    }

    // MARK: - AVAudioPlayerDelegate

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        MainActor.assumeIsolated {
            if self.previewPlayer?.isPlaying == false {
                self.stopPreview()
            }
            self.oneShotPlayers.removeAll { !$0.isPlaying }
        }
    }

    // MARK: - Audio File Resolution

    static func audioFileURL(named assetName: String) -> URL? {
        let url = URL(fileURLWithPath: assetName)
        let name = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension

        // 1. Direct bundle lookup in Bundle.main
        if let bundleURL = Bundle.main.url(forResource: name, withExtension: ext) {
            return bundleURL
        }
        if let bundleURL = Bundle.main.url(forResource: assetName, withExtension: nil) {
            return bundleURL
        }

        // 2. Class bundle and all available bundles
        let classBundle = Bundle(for: SoundCenter.self)
        if let bundleURL = classBundle.url(forResource: name, withExtension: ext) ?? classBundle.url(forResource: assetName, withExtension: nil) {
            return bundleURL
        }

        for bundle in Bundle.allBundles + Bundle.allFrameworks {
            if let bundleURL = bundle.url(forResource: name, withExtension: ext) ?? bundle.url(forResource: assetName, withExtension: nil) {
                return bundleURL
            }
        }

        // 3. Check sibling TodayFocus.app in build products
        if let productsDir = Bundle.main.bundleURL.deletingLastPathComponent() as URL? {
            let appCandidate = productsDir.appendingPathComponent("TodayFocus.app")
            if let appBundle = Bundle(url: appCandidate),
               let bundleURL = appBundle.url(forResource: name, withExtension: ext) ?? appBundle.url(forResource: assetName, withExtension: nil) {
                return bundleURL
            }
        }

        // 4. Fallback to resourceURL search (handles both flat and nested Audio structures)
        if let resourceURL = Bundle.main.resourceURL {
            let directCandidate = resourceURL.appendingPathComponent(assetName)
            if FileManager.default.fileExists(atPath: directCandidate.path) {
                return directCandidate
            }
            let audioSubfolder = resourceURL.appendingPathComponent("Audio", isDirectory: true)
            let inAudioCandidate = audioSubfolder.appendingPathComponent(assetName)
            if FileManager.default.fileExists(atPath: inAudioCandidate.path) {
                return inAudioCandidate
            }

            let enumerator = FileManager.default.enumerator(
                at: resourceURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
            while let candidate = enumerator?.nextObject() as? URL {
                if candidate.lastPathComponent == assetName {
                    return candidate
                }
            }
        }

        // 5. Fallback to repository source resources in test/debug environments
        let devAudioPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Audio")
            .path
        let devAudioURL = URL(fileURLWithPath: devAudioPath)
        if FileManager.default.fileExists(atPath: devAudioPath) {
            let enumerator = FileManager.default.enumerator(
                at: devAudioURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
            while let candidate = enumerator?.nextObject() as? URL {
                if candidate.lastPathComponent == assetName {
                    return candidate
                }
            }
        }

        return nil
    }
}
