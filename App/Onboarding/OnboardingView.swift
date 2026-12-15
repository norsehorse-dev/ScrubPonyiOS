import SwiftUI

/// First-run flow: a prominent "Choose your language" screen, then the four-page
/// tour. Reachable again from Settings → Replay the tour, so it must not assume
/// it's truly the first thing the user ever sees.
struct OnboardingView: View {
    let onFinish: () -> Void

    // Observing the manager makes both stages re-render live when the language
    // is changed, so the tour picks up the choice made on the first screen.
    @ObservedObject private var localization = LocalizationManager.shared

    private enum Stage { case language, tour }
    @State private var stage: Stage = .language
    @State private var page = 0

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            switch stage {
            case .language: languageStage
            case .tour:     tourStage
            }
        }
    }

    // MARK: - Stage 1: choose your language

    /// Continue stays pinned at the bottom. Above it, with enough height the
    /// list scrolls inside a centred layout; with less (a phone on its side)
    /// the whole upper part scrolls and the list is laid out in full, so there
    /// is never a scroll view inside a scroll view.
    private var languageStage: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .vertical) {
                languageContent(listScrolls: true).frame(minHeight: 400)
                ScrollView { languageContent(listScrolls: false) }
            }

            Button {
                withAnimation { stage = .tour }
            } label: {
                Text(L.onboardContinue)
                    .font(.headline)
                    .foregroundStyle(Palette.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14))
            }
            .accessibilityIdentifier("onboardingContinueButton")
            .padding(.top, 16)
        }
        .padding(24)
    }

    private var languageList: some View {
        VStack(spacing: 0) {
            ForEach(Array(LocalizationManager.options.enumerated()), id: \.element.id) { index, option in
                if index > 0 {
                    Rectangle().fill(Palette.line).frame(height: 1)
                }
                Button {
                    localization.set(option.code)
                } label: {
                    HStack {
                        Text(option.code == nil ? L.languageSystem : option.name)
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        if option.code == localization.language {
                            Image(systemName: "checkmark").foregroundStyle(Palette.accent)
                        }
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 14)
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            }
        }
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
    }

    private func languageContent(listScrolls: Bool) -> some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Circle().fill(Palette.panel).frame(width: 112, height: 112)
                Text("🌐").font(.spDisplay)
            }
            Text(L.onboardLanguageTitle)
                .font(.spHeadline)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .padding(.top, 28)

            if listScrolls {
                ScrollView { languageList }
                    .padding(.top, 24)
                    .frame(maxHeight: 360)
            } else {
                languageList.padding(.top, 24)
            }

            Spacer()
        }
    }

    // MARK: - Stage 2: the tour

    private struct Page {
        let glyph: String
        let title: String
        let body: String
        var accentTitle = false
    }

    // Computed so the L lookups re-read on every render — a late language change
    // still updates the pages.
    private var pages: [Page] {
        [
            Page(glyph: "🐴", title: L.onboardWelcomeTitle, body: L.onboardWelcomeBody, accentTitle: true),
            Page(glyph: "🔒", title: L.onboardLocalTitle, body: L.onboardLocalBody),
            Page(glyph: "🖼", title: L.onboardFormatsTitle, body: L.onboardFormatsBody),
            Page(glyph: "📤", title: L.onboardShareTitle, body: L.onboardShareBody)
        ]
    }

    private var tourStage: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < pages.count - 1 {
                    Button(L.onboardSkip, action: onFinish)
                        .foregroundStyle(Palette.dim)
                        .accessibilityIdentifier("onboardingSkipButton")
                } else {
                    Color.clear.frame(height: 30)
                }
            }
            .padding(.bottom, 8)

            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    pageContent(pages[index]).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            pageIndicator

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    onFinish()
                }
            } label: {
                Text(page < pages.count - 1 ? L.onboardNext : L.onboardStart)
                    .font(.headline)
                    .foregroundStyle(Palette.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14))
            }
            .accessibilityIdentifier("onboardingNextButton")
            .padding(.top, 24)
        }
        .padding(24)
    }

    private func pageContent(_ p: Page) -> some View {
        FitsOrScrolls { pageLayout(p) }
    }

    private func pageLayout(_ p: Page) -> some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Circle().fill(Palette.panel).frame(width: 112, height: 112)
                Text(p.glyph).font(.spDisplay)
            }
            Text(p.title)
                .font(.spHeadline)
                .foregroundStyle(p.accentTitle ? Palette.accentBright : Palette.ink)
                .multilineTextAlignment(.center)
                .padding(.top, 36)
            Text(p.body)
                .font(.body)
                .foregroundStyle(Palette.dim)
                .multilineTextAlignment(.center)
                .padding(.top, 14)
                .padding(.horizontal, 8)
            Spacer()
        }
    }

    private var pageIndicator: some View {
        HStack(spacing: 8) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule()
                    .fill(index == page ? Palette.accent : Palette.line)
                    .frame(width: index == page ? 22 : 8, height: 8)
                    .animation(.easeInOut(duration: 0.2), value: page)
            }
        }
    }
}

#Preview {
    OnboardingView(onFinish: {})
        .preferredColorScheme(.dark)
}
