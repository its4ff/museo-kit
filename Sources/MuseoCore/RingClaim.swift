import Foundation

/// What kind of device this app is, as it tells the ring when it claims the audio.
public enum RingClaimRole: UInt8, Sendable {
    /// The ring's home: holds go here unless a computer claims them.
    case phone = 0
    /// A computer on the ring's second link: holds go here once it claims, and its own
    /// button map is the one in use.
    case computer = 1
}

// MARK: - Claiming the audio

/// Two-link firmware lets the ring keep the iphone and a computer linked at once. Streamed
/// audio goes to whichever link claimed last, and back to the first link (the iphone) when
/// the claimer drops. A computer claims as soon as it links, before it reads the button map,
/// because the claim is how the ring knows which map is this link's.
extension RingBLEManager {
    /// Claims the audio for this link, when `claimsAudioAs` is set. Waits out a sync, a
    /// delete or a button map write first: all of them answer on `0xE0`, and so does this.
    public func claimAudio() {
        claimAudio(waits: 20)
    }

    private func claimAudio(waits: Int) {
        guard isProtocolReady, let role = claimsAudioAs else { return }
        if isSyncingOffline || pendingDeletion != nil || pendingButtonMapWrite != nil {
            guard waits > 0 else {
                print("[muse][claim] the ring stayed busy, not claimed")
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.claimAudio(waits: waits - 1)
            }
            return
        }
        print("[muse][claim] claiming the audio as a \(role == .computer ? "computer" : "phone")")
        send(.setClaim, payload: Data([role.rawValue]))
        // A claim that changes nothing gets no note, so ask once it has landed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.requestClaim()
        }
    }

    /// Asks the ring who has the audio. Older firmware doesn't answer, and `audioIsHere`
    /// stays nil.
    public func requestClaim() {
        guard isProtocolReady else { return }
        send(.getClaim)
    }

    /// `0x31`: 1 when this link gets the audio.
    func handleClaim(_ payload: Data) {
        guard let byte = payload.first else { return }
        let isHere = byte == 1
        print("[muse][claim] the audio is \(isHere ? "here" : "on the other link")")
        if audioIsHere != isHere { audioIsHere = isHere }
    }
}
