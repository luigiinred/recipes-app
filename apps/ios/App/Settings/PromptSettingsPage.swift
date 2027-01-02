import RecipeKit
import SwiftUI

/// One of the on-device model's instructions, to read, replace or set back.
struct PromptSettingsPage: View {
    let action: AIAction
    @AppStorage private var customized: Bool
    @AppStorage private var text: String
    @State private var confirmingReset = false

    init(action: AIAction) {
        self.action = action
        _customized = AppStorage(wrappedValue: false, action.isCustomizedKey)
        _text = AppStorage(wrappedValue: "", action.textKey)
    }

    var body: some View {
        ThemedForm {
            Section {
                Toggle("Customize This Prompt", isOn: customizing)
            } footer: {
                Text(action.summary)
            }
            Section {
                if customized {
                    TextEditor(text: $text)
                        .appFont(.callout)
                        .frame(minHeight: 280)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.sentences)
                        #endif
                } else {
                    Text(action.defaultInstructions)
                        .appFont(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } header: {
                Text(customized ? "Your Prompt" : "Default Prompt")
            } footer: {
                if customized {
                    Text("Only the instructions change. The app still decides what the model hands back, so a prompt can't break an import. Leave it empty to use the default.")
                } else {
                    Text("This is what the model is told today. Turn on Customize to start from it and make it your own.")
                }
            }
            if customized {
                Section {
                    Button("Reset to Default Prompt…") { confirmingReset = true }
                        .disabled(text == action.defaultInstructions)
                }
            }
        }
        .settingsForm()
        .alert("Delete Your Prompt?", isPresented: $confirmingReset) {
            Button("Delete and Reset", role: .destructive) { text = action.defaultInstructions }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The text you wrote is replaced with the default. You can't undo this.")
        }
        .settingsPage(action.title)
    }

    private var customizing: Binding<Bool> {
        Binding(
            get: { customized },
            set: { on in
                if on, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = action.defaultInstructions }
                customized = on
            }
        )
    }
}
