import SwiftUI

@main
struct LoverApp: App {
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
                .task { await repository.bootstrap() }
        }
    }
}
