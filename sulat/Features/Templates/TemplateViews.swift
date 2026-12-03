import SwiftUI

struct TemplateLibraryView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    @State private var writing: JournalEntry?
    @State private var editing: JournalTemplate?
    @State private var deleting: JournalTemplate?
    @State private var failed = false
    var body: some View {
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            Button { writing = JournalEntry() } label: {
                Text("Free writing").frame(minHeight: 44).contentShape(Rectangle())
            }
            Button { editing = JournalTemplate(name: "", prompts: [GuidedPrompt(text: "")]) } label: {
                Text("Create template").frame(minHeight: 44).contentShape(Rectangle())
            }
            ForEach(journal.templates) { template in
                Button { writing = template.entry() } label: {
                    Text(template.name).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(8).contentShape(Rectangle())
                }
                    .contextMenu {
                        Button("Duplicate template") { perform { try journal.duplicateTemplate(template) } }
                        if journal.customTemplates.contains(where: { $0.id == template.id }) {
                            Button("Edit template") { editing = template }
                            Button("Delete template", role: .destructive) { deleting = template }
                        }
                    }
            }
          }.buttonStyle(.plain).font(.body).foregroundStyle(palette.primary.color)
            .frame(maxWidth: .infinity, alignment: .leading).padding(24)
        }.background(palette.background.color).navigationTitle("Templates").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button("Close") { dismiss() }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false))
                .padding(16).background(palette.surface.color)
        }
        .sheet(item: $writing) { entry in NavigationStack { JournalEditorView(entry: entry) }.modifier(JournalPrivacyCover()) }
        .sheet(item: $editing) { value in NavigationStack { TemplateEditorView(template: value) }.modifier(JournalPrivacyCover()) }
        .confirmationDialog("Delete this template?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete template", role: .destructive) { if let deleting { perform { try journal.deleteTemplate(deleting) } }; deleting = nil }
        } message: { Text("Existing entries keep their saved prompts and answers.") }
        .alert("Template change could not be saved", isPresented: $failed) { Button("OK", role: .cancel) {} }
    }
    private func perform(_ action: () throws -> Void) { do { try action() } catch { failed = true } }
}

private struct TemplateEditorView: View {
    @Environment(JournalSession.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    @State var template: JournalTemplate
    @State private var failed = false
    @State private var discard = false
    private enum Field: Hashable { case name, prompt(UUID) }
    @FocusState private var focused: Field?
    var body: some View {
        Form {
            TextField("Template name", text: $template.name).accessibilityIdentifier("templateName").focused($focused, equals: .name)
            Section("Prompts") {
                ForEach($template.prompts) { $prompt in
                    TextEditor(text: $prompt.text).frame(minHeight: 100)
                        .scrollContentBackground(.hidden).focused($focused, equals: .prompt(prompt.id))
                        .accessibilityLabel("Prompt").accessibilityIdentifier("templatePrompt-" + prompt.id.uuidString)
                }
                    .onDelete { template.prompts.remove(atOffsets: $0) }
                Button("Add prompt") { template.prompts.append(GuidedPrompt(text: "")) }
            }
            Button("Save template") { do { try journal.saveTemplate(template); dismiss() } catch { failed = true } }
                .accessibilityIdentifier("saveTemplate")
            Button("Cancel", role: .cancel) { discard = true }
        }.navigationTitle("Custom template").interactiveDismissDisabled()
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done editing") { focused = nil }.accessibilityIdentifier("templateKeyboardDone") } }
        .alert("Add a name and nonempty prompts", isPresented: $failed) { Button("OK", role: .cancel) {} }
        .confirmationDialog("Discard unsaved template changes?", isPresented: $discard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
        }
    }
}
