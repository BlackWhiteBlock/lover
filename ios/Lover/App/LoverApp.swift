import SwiftUI

@main
struct LoverApp: App {
    @UIApplicationDelegateAdaptor(LoverAppDelegate.self) private var appDelegate
    @State private var repository = AppRepository()

    init() {
        LoverFont.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(repository)
                .environment(repository.notices)
                .environment(repository.session)
                .task {
                    LoverPush.onToken = { id in
                        Task { await repository.reportPush(id) }
                    }
                    LoverPush.onNotification = {
                        Task { await repository.refreshSessionQuietly() }
                    }
                    await repository.bootstrap()
                }
        }
    }
}
