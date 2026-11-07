import Foundation
import LiveKit

final class RoomDelegateProxy: NSObject, RoomDelegate, @unchecked Sendable {
    private weak var session: RoomViewModel?

    init(session: RoomViewModel) {
        self.session = session
    }

    private func forward(_ action: @escaping @MainActor (RoomViewModel) -> Void) {
        Task { @MainActor [weak session] in
            guard let session else { return }
            action(session)
        }
    }

    nonisolated func roomDidConnect(_: Room) {
        forward { $0.handleConnected() }
    }

    nonisolated func room(_: Room, didUpdateConnectionState connectionState: ConnectionState, from _: ConnectionState) {
        switch connectionState {
        case .connected:
            forward { $0.handleConnected() }
        case .reconnecting:
            forward { $0.handleReconnecting() }
        case .disconnected:
            forward { $0.handleDisconnected(error: nil) }
        case .connecting, .disconnecting:
            break
        @unknown default:
            break
        }
    }

    nonisolated func roomIsReconnecting(_: Room) {
        forward { $0.handleReconnecting() }
    }

    nonisolated func roomDidReconnect(_: Room) {
        forward { $0.handleConnected() }
    }

    nonisolated func room(_: Room, didStartReconnectWithMode _: ReconnectMode) {
        forward { $0.handleReconnecting() }
    }

    nonisolated func room(_: Room, didCompleteReconnectWithMode _: ReconnectMode) {
        forward { $0.handleConnected() }
    }

    nonisolated func room(_: Room, didFailToConnectWithError error: LiveKitError?) {
        forward { $0.handleDisconnected(error: error) }
    }

    nonisolated func room(_: Room, didDisconnectWithError error: LiveKitError?) {
        forward { $0.handleDisconnected(error: error) }
    }

    nonisolated func room(_: Room, participantDidConnect _: RemoteParticipant) {
        forward { $0.refreshRoster() }
    }

    nonisolated func room(_: Room, participantDidDisconnect _: RemoteParticipant) {
        forward { $0.refreshRoster() }
    }

    nonisolated func room(_: Room, participant _: LocalParticipant, didPublishTrack _: LocalTrackPublication) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(_: Room, participant _: LocalParticipant, didUnpublishTrack _: LocalTrackPublication) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(_: Room, participant _: RemoteParticipant, didPublishTrack _: RemoteTrackPublication) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(_: Room, participant _: RemoteParticipant, didUnpublishTrack _: RemoteTrackPublication) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(_: Room, participant _: RemoteParticipant, didSubscribeTrack _: RemoteTrackPublication) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(_: Room, participant _: RemoteParticipant, didUnsubscribeTrack _: RemoteTrackPublication) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(_: Room, participant _: RemoteParticipant, trackPublication _: RemoteTrackPublication, didUpdateStreamState _: StreamState) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(_: Room, participant _: Participant, trackPublication _: TrackPublication, didUpdateIsMuted _: Bool) {
        forward { $0.refreshTracks() }
    }

    nonisolated func room(
        _: Room,
        participant: RemoteParticipant?,
        didReceiveData data: Data,
        forTopic topic: String,
        encryptionType _: EncryptionType
    ) {
        forward { $0.receiveChatData(data, topic: topic, participant: participant) }
    }
}
