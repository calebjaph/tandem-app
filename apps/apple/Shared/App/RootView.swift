import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            if let room = app.activeRoom {
                #if os(macOS)
                MacRoomView(viewModel: room)
                #else
                IOSRoomView(viewModel: room)
                #endif
            } else {
                HomeView()
            }
        }
        .animation(.easeInOut(duration: 0.22), value: app.activeRoom != nil)
        #if os(macOS)
        .frame(minWidth: 960, minHeight: 640)
        #endif
        .onOpenURL { url in
            app.handleDeepLink(url)
        }
    }
}
