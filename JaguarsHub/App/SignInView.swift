import SwiftUI

struct SignInView: View {
    @EnvironmentObject var hub: HubStore
    enum Mode { case signIn, signUp }
    @State private var mode: Mode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var message = ""
    @State private var busy = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.05), Color(red: 0.08, green: 0.04, blue: 0.09)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Logo().frame(width: 96, height: 96)
                if hub.role == .pending { waiting } else { form }
            }
            .padding(32)
            .frame(width: 400)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.jagPink.opacity(0.6)))
            .shadow(color: .jagPink.opacity(0.25), radius: 30)
        }
        .environment(\.colorScheme, .dark)
    }

    var waiting: some View {
        VStack(spacing: 12) {
            Text("Almost in").font(.title.bold()).foregroundStyle(Color.jagPink)
            Text("Your account (\(hub.email)) is waiting for Coach Steve to approve it. Once he does, click Check Again.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button {
                busy = true; Task { await hub.determineRole(); busy = false; if hub.role == .pending { message = "Not approved yet." } }
            } label: { Text("Check Again").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large).disabled(busy)
            Button("Sign Out") { Task { await hub.signOut() } }.buttonStyle(.link)
            Text(message).font(.callout).foregroundStyle(Color.jagGold).frame(minHeight: 18)
        }
    }

    var form: some View {
        VStack(spacing: 12) {
            Text(mode == .signIn ? "Jaguars Hub" : "Player Sign Up").font(.title.bold()).foregroundStyle(Color.jagPink)
            Text(mode == .signIn
                 ? "Coaches and players sign in here. Players see the Playbook and Inbox after Coach Steve approves them."
                 : "Create your Jaguars account. Coach Steve approves every player before the Playbook opens.")
                .multilineTextAlignment(.center).font(.callout).foregroundStyle(.secondary)
            VStack(spacing: 8) {
                if mode == .signUp { TextField("First and last name", text: $name) }
                TextField("Email", text: $email).textContentType(.username)
                SecureField("Password (8+ characters)", text: $password).textContentType(.password)
                    .onSubmit(go)
            }
            .textFieldStyle(.roundedBorder).controlSize(.large)
            Button(action: go) {
                Text(mode == .signIn ? "Sign In" : "Create Account").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction).disabled(busy)
            Button(mode == .signIn ? "New player? Create an account" : "I already have an account") {
                mode = mode == .signIn ? .signUp : .signIn; message = ""
            }.buttonStyle(.link)
            Text(message).font(.callout).foregroundStyle(Color.jagGold).multilineTextAlignment(.center).frame(minHeight: 18)
        }
    }

    func go() {
        let e = email.trimmingCharacters(in: .whitespaces), n = name.trimmingCharacters(in: .whitespaces)
        if mode == .signUp && n.count < 3 { message = "Enter your first and last name."; return }
        guard !e.isEmpty, password.count >= 8 else { message = "Enter your email and a password of at least 8 characters."; return }
        busy = true; message = mode == .signIn ? "Signing in…" : "Creating your account…"
        Task {
            defer { busy = false }
            do {
                if mode == .signIn {
                    try await hub.signIn(email: e, password: password)
                    message = ""
                } else {
                    let inNow = try await hub.signUp(name: n, email: e, password: password)
                    if !inNow { mode = .signIn; message = "Account created. Coach Steve will approve it, then sign in here." }
                    else { message = "" }
                }
                password = ""
            } catch {
                let m = error.localizedDescription
                message = m.localizedCaseInsensitiveContains("confirm") ? "Coach Steve hasn't approved this account yet. Try again after he does." : m
            }
        }
    }
}

struct Logo: View {
    var body: some View {
        if let img = NSImage(named: "jae-logo") {
            Image(nsImage: img).resizable().scaledToFit().clipShape(Circle())
        } else {
            Image(systemName: "pawprint.circle.fill").resizable().scaledToFit().foregroundStyle(Color.jagPink)
        }
    }
}
