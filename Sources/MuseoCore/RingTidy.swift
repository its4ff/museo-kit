import Foundation

/// The tidy: with `autoClearRingStorage` on, each recording leaves the ring once it's saved
/// on this device, one at a time (Treaty `0x1B`), instead of a wipe of the whole ring.
///
/// Why one at a time: a Mac and an iphone can share one ring, and a wipe after one of them
/// synced took what the other hadn't brought in. Why at all: the ring's file system slows
/// with every file it holds, and at about 80 a double click took seconds to light amber.
///
/// The rules (from KIT-1.2 item 7):
/// - only after a sync pass, a file list or a save, never while listing, syncing or decoding
/// - only recordings saved on this device (`syncedOfflineKeys`), so a recording that failed
///   to decode, or one from before this device's line, stays
/// - empty files only once a newer file is listed (the newest may still be filling)
/// - oldest first, one delete in flight, a beat between them
/// - `deletionRefusal(for:)` still guards each one: the ring deletes the first file with a
///   number, so every file sharing it must be safe to lose
/// - a busy ring, no answer or an error ends the pass; the next sync tries again
extension RingBLEManager {
    /// Starts a tidy pass after `delay`, unless one is already set to start or running.
    /// Safe to call often: it waits for its turn and does nothing with the switch off.
    func scheduleRingTidy(after delay: TimeInterval) {
        guard autoClearRingStorage, !isTidyingRing else { return }
        tidyWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.tidyWorkItem = nil
            self?.startRingTidy()
        }
        tidyWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// What a tidy pass would delete now, oldest first.
    var tidyCandidates: [RingFile] {
        let newest = ringFiles.map(\.entryIndex).max() ?? 0
        return ringFiles
            .filter { file in
                if file.size == 0 { return file.entryIndex < newest }
                return syncedOfflineKeys.contains(file.syncKey)
            }
            .sorted { $0.entryIndex < $1.entryIndex }
    }

    private var canTidyNow: Bool {
        autoClearRingStorage && isProtocolReady && canTransferOfflineFiles && !isOfflineSyncBusy
            && pendingDeletion == nil && hasWholeFileList && !isFirmwareUpdateInProgress
    }

    private func startRingTidy() {
        guard canTidyNow, !isTidyingRing else { return }
        let files = tidyCandidates
        guard !files.isEmpty else { return }
        isTidyingRing = true
        print("[muse][tidy] taking \(files.count) saved recording(s) off the ring")
        tidyNext(files, deleted: 0)
    }

    private func tidyNext(_ files: [RingFile], deleted: Int) {
        // A sync, a recording or a lost link stops the pass where it is.
        guard canTidyNow else {
            endRingTidy(deleted: deleted, left: files.count, why: "the ring got busy")
            return
        }
        // A button map write answers on the same code as a delete: let it go first.
        if pendingButtonMapWrite != nil || isButtonMapWriteQueued {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.tidyNext(files, deleted: deleted)
            }
            return
        }
        guard let file = files.first else {
            endRingTidy(deleted: deleted, left: 0, why: nil)
            return
        }
        let rest = Array(files.dropFirst())
        deleteRingFile(file) { [weak self] result in
            guard let self else { return }
            switch result {
            case .deleted:
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    self.tidyNext(rest, deleted: deleted + 1)
                }
            case .refused, .notFound:
                // Kept on purpose (shares its number with an unsaved one), or already gone.
                self.tidyNext(rest, deleted: deleted)
            case .busy, .timedOut, .failed:
                self.endRingTidy(deleted: deleted, left: files.count, why: "\(result)")
            }
        }
    }

    private func endRingTidy(deleted: Int, left: Int, why: String?) {
        isTidyingRing = false
        let reason = why.map { ", stopped: \($0)" } ?? ""
        print("[muse][tidy] took \(deleted) off the ring, \(left) left for later\(reason)")
        // Deletes leave the last list's counts behind: a fresh list sets them right, and
        // new recordings count from there.
        if deleted > 0, isProtocolReady, !isOfflineSyncBusy {
            requestRingFileList()
        }
    }
}
