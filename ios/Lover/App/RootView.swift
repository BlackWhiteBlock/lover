import SwiftUI

private enum RootContentState {
    case loading
    case auth
    case onboarding
    case main
}

enum ThemeRevealDecision: Equatable {
    case skip, present, markShown

    static func evaluate(linked: Bool, linkId: String?, shownId: String?, handledId: String?, baselineLinked: Bool) -> Self {
        guard linked, let linkId, !linkId.isEmpty, shownId != linkId, handledId != linkId else { return .skip }
        return baselineLinked ? .markShown : .present
    }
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
                            Group {
                                if repository.bootstrapFailed {
                                    VStack(spacing: 16) {
                                        Text("暂时无法读取登录状态，请解锁后重试")
                                        Button("重新加载") { Task { await repository.bootstrap() } }
                                    }
                                } else {
                                    ProgressView()
                                }
                            }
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
            Task {
                if repository.bootstrapFailed { await repository.bootstrap() }
                else { await repository.refreshSessionQuietly() }
            }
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
        let decision = ThemeRevealDecision.evaluate(linked: session.linked, linkId: session.coupleLinkId,
                                                    shownId: session.coupleThemeRevealShownLinkId,
                                                    handledId: handledLinkId, baselineLinked: baselineLinked)
        guard decision != .skip, let linkId = session.coupleLinkId else { return }
        handledLinkId = linkId
        if decision == .present {
            revealVisible = true
        } else {
            repository.markRevealShown(linkId)
        }
    }
}
