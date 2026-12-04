import SwiftUI
import DoThisNowKit

/// Settings > Alexa: scan the setup code from the computer, then the phone
/// keeps Alexa's copy of "what to do" up to date.
struct AlexaSettingsView: View {
    @Environment(AppModel.self) private var model
    private let link = AlexaLink.shared
    @State private var scanning = false
    @State private var pasted = ""
    @State private var badCode = false
    @State private var confirmingOff = false

    var body: some View {
        Form {
            if link.isOn {
                Section {
                    LabeledContent("Status", value: link.sending ? "Sending…" : (link.lastError == nil ? "On" : "Needs a look"))
                    LabeledContent("Last sent", value: link.lastSent.map { model.formats.when($0, now: Date()) } ?? "Not yet")
                    if let error = link.lastError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    Button("Send now") { Task { await link.send() } }
                        .disabled(link.sending)
                } footer: {
                    Text("Your phone sends Alexa a locked copy of its best picks when you change something, when you leave the app, and a few times a day in the background. Only your phone and your Alexa skill hold the key.")
                }

                Section("Things to say") {
                    say("Alexa, ask Do This Now what I should do.")
                    say("Alexa, ask Do This Now what’s next.")
                    say("Alexa, ask Do This Now: I’m in the family room and I have 20 minutes.")
                    say("Then: “Something else.”")
                    say("Alexa, tell Do This Now this is the family room.")
                }

                Section {
                    Button("Turn off Alexa", role: .destructive) { confirmingOff = true }
                } footer: {
                    Text("To make the room work, put the room in a task’s title or notes, like “Sort toy bins, family room”.")
                }
            } else {
                Section {
                    Button("Scan the setup code") { scanning = true }
                    TextField("Or paste the setup code", text: $pasted, axis: .vertical)
                        .font(.footnote.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if !pasted.isEmpty {
                        Button("Connect") { connect(pasted) }
                    }
                } footer: {
                    Text("Ask Alexa what to do next. Run the Alexa setup on your computer first; it shows the code to scan. Until then, nothing leaves this phone.")
                }
            }
        }
        .tint(Theme.accent)
        .navigationTitle("Alexa")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $scanning) {
            AlexaScanView { code in
                scanning = false
                connect(code)
            } cancel: {
                scanning = false
            }
        }
        .alert("That isn’t an Alexa setup code", isPresented: $badCode) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Scan the code the Alexa setup shows on your computer.")
        }
        .confirmationDialog("Turn off Alexa?", isPresented: $confirmingOff, titleVisibility: .visible) {
            Button("Turn off", role: .destructive) { link.disconnect() }
        } message: {
            Text("Your phone stops sending. To turn it back on, scan the setup code again.")
        }
    }

    private func say(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.ink)
    }

    private func connect(_ code: String) {
        if link.connect(code: code) {
            pasted = ""
            model.show("Alexa is on. Sending your list now.")
        } else {
            badCode = true
        }
    }
}

/// The camera, looking for the setup code.
private struct AlexaScanView: View {
    let found: (String) -> Void
    let cancel: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            if CodeScanner.isSupported {
                CodeScanner(paused: false) { payload in
                    if AlexaSetup(code: payload) != nil { found(payload) }
                }
                .ignoresSafeArea()
            } else {
                Text("This iPhone’s camera can’t scan codes here. Paste the code instead.")
                    .foregroundStyle(.white)
                    .padding()
            }
            HStack {
                Text("Point at the setup code on your computer")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button("Cancel", action: cancel)
                    .foregroundStyle(.white)
                    .fontWeight(.semibold)
            }
            .padding(20)
            .background(.black.opacity(0.5))
        }
    }
}
