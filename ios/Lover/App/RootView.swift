import SwiftUI

private enum RootContentState {
    case loading
    case auth
    case onboarding
    case main
}

struct RootView: View {
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @Environment(\.scenePhase) private var scenePhase

    @State private var splashDone = false
    @State private var revealVisible = false
    @State private var baselineCaptured = false
    @State private var baselineLinked = false
    @State private var handledLinkId: String?

    var body: some View {
        let session = repository.session
        let contentState = rootContentState(session)
        let solo = session.accessToken != nil && !revealVisible && !session.linked
        ZStack {
            LoverTheme(solo: solo) {
                ZStack {
                    Group {
                        switch contentState {
                        case .loading:
                            ProgressView()
                                .controlSize(.large)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(solo ? MoodPalette.soleil.background : MoodPalette.couple.background)
                        case .auth:
                            AuthView()
                        case .onboarding:
                            OnboardingView()
                        case .main:
                            MainShellView()
                        }
                    }
                    if splashDone {
                        LoverNoticeBanner()
                    }
                    if revealVisible {
                        ThemeRevealOverlay {
                            if let id = session.coupleLinkId {
                                repository.markRevealShown(id)
                            }
                            revealVisible = false
                        }
                    }
                    if !splashDone {
                        SplashView { splashDone = true }
                    } else {
                        AppUpdateHost()
                    }
                }
            }
        }
        .onChange(of: session.accessToken) { _, token in
            if token == nil {
                notices.clear()
                revealVisible = false
                baselineCaptured = false
                baselineLinked = false
                handledLinkId = nil
            }
        }
        .onChange(of: linkSignature, initial: true) { _, _ in
            noteLink()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await repository.refreshSessionQuietly() }
        }
    }

    private func rootContentState(_ session: SessionStore) -> RootContentState {
        guard session.sessionLoaded else { return .loading }
        guard session.accessToken != nil else { return .auth }
        guard session.sessionReady else { return .loading }
        return session.profileCompleted ? .main : .onboarding
    }

    private var linkSignature: String {
        let session = repository.session
        return "\(session.sessionLoaded)|\(session.sessionReady)|\(session.accessToken ?? "")|\(session.linked)|\(session.coupleLinkId ?? "")|\(session.coupleThemeRevealShownLinkId ?? "")"
    }

    private func noteLink() {
        let session = repository.session
        guard session.sessionLoaded, session.accessToken != nil else { return }
        if !baselineCaptured {
            baselineLinked = session.linked
            baselineCaptured = true
            if !session.sessionReady { return }
        }
        guard session.sessionReady else { return }
        guard session.linked, let linkId = session.coupleLinkId, !linkId.isEmpty else { return }
        guard session.coupleThemeRevealShownLinkId != linkId, handledLinkId != linkId else { return }
        handledLinkId = linkId
        if baselineLinked == false {
            revealVisible = true
        } else {
            repository.markRevealShown(linkId)
        }
    }
}
