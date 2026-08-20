import SwiftUI

/// In-app language switcher. Tapping a language applies it immediately through
/// `LocalizationManager` — the whole app re-renders in the new language on the
/// spot, no relaunch and no trip to iOS Settings.
struct LanguagePickerView: View {
    @ObservedObject private var localization = LocalizationManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(LocalizationManager.options) { option in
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
                    }
                    .listRowBackground(Palette.panel)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(L.languageSheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.close) { dismiss() }.tint(Palette.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
