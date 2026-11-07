import XCTest

final class TandemLogicTests: XCTestCase {
    func testBaseURLNormalization() {
        XCTAssertEqual(RoomAPIService.normalizeBaseURL("192.168.1.20:8080")?.absoluteString, "http://192.168.1.20:8080")
        XCTAssertEqual(RoomAPIService.normalizeBaseURL("https://api.tandem.example/")?.absoluteString, "https://api.tandem.example")
        XCTAssertNil(RoomAPIService.normalizeBaseURL(""))
        XCTAssertNil(RoomAPIService.normalizeBaseURL("ftp://example.com"))
    }

    @MainActor
    func testJoinCodeInputIsNormalizedAndLimited() {
        let viewModel = JoinRoomViewModel()
        viewModel.updateCode(" abcd-2345xyz9 ")
        XCTAssertEqual(viewModel.code, "ABCD2345")
        XCTAssertEqual(viewModel.normalizedCode, "ABCD2345")
        XCTAssertTrue(viewModel.canSubmit)

        viewModel.updateCode("ILOU0189")
        XCTAssertEqual(viewModel.code, "89")
    }

    func testChatEnvelopeRoundTrip() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let original = ChatEnvelope(senderName: "Caleb", text: "Hola")
        let data = try encoder.encode(original)
        let decoded = try decoder.decode(ChatEnvelope.self, from: data)

        XCTAssertEqual(decoded.id, original.id)
        XCTAssertEqual(decoded.senderName, "Caleb")
        XCTAssertEqual(decoded.text, "Hola")
    }

    func testSessionStateActivity() {
        XCTAssertTrue(SessionState.connected.isActive)
        XCTAssertTrue(SessionState.broadcasting.isActive)
        XCTAssertTrue(SessionState.reconnecting.isActive)
        XCTAssertFalse(SessionState.idle.isActive)
        XCTAssertFalse(SessionState.disconnected.isActive)
    }
}
