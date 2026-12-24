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
            JagBackground()
            VStack(spacing: 18) {
                Logo().frame(width: 104, height: 104).neon(.jagPink, radius: 22)
                if hub.role == .pending { waiting } else { form }
            }
            .padding(30)
            .frame(maxWidth: 410)
            .background(Color(hex: 0x0F111A), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.jagPink, lineWidth: 1))
            .shadow(color: .jagPink.opacity(0.35), radius: 40)
            .padding(.horizontal, 18)
        }
    }

    var waiting: some View {
        VStack(spacing: 14) {
            Text("ALMOST IN").font(.jagDisplay(24)).foregroundStyle(Color.jagPink).neon()
            Text("Your account (\(hub.email)) is waiting for Coach Steve to approve it. Once he does, click Check Again.")
                .multilineTextAlignment(.center).foregroundStyle(Color.jagMute)
            Button {
                busy = true; Task { await hub.determineRole(); busy = false; if hub.role == .pending { message = "Not approved yet." } }
            } label: { Text("Check Again").frame(maxWidth: .infinity) }
                .buttonStyle(.jagProminent).disabled(busy)
            Button { Task { await hub.signOut() } } label: { Text("Sign Out").frame(maxWidth: .infinity) }
                .buttonStyle(.jag(.jagBlue, prominent: false))
            Text(message).font(.jagBody(13)).foregroundStyle(Color.jagGold).frame(minHeight: 18)
        }
    }

    var form: some View {
        VStack(spacing: 12) {
            Text(mode == .signIn ? "SIGN IN" : "PLAYER SIGN UP").font(.jagDisplay(24)).foregroundStyle(Color.jagPink).neon()
            Text(mode == .signIn
                 ? "Players and coaches sign in here. Players see the Playbook after Coach Steve approves them."
                 : "Create your Jaguars account. Coach Steve approves every player before the Playbook opens.")
                .multilineTextAlignment(.center).font(.jagBody(13.5)).foregroundStyle(Color.jagMute)
            VStack(spacing: 10) {
                if mode == .signUp { TextField("First and last name", text: $name).jagField() }
                TextField("Email", text: $email).textContentType(.username).jagField()
                SecureField("Password (8+ characters)", text: $password).textContentType(.password).jagField()
                    .onSubmit(go)
            }
            .padding(.top, 4)
            Button(action: go) {
                Text(mode == .signIn ? "Sign In" : "Create Account").frame(maxWidth: .infinity)
            }
            .buttonStyle(.jagProminent).keyboardShortcut(.defaultAction).disabled(busy)
            Button {
                mode = mode == .signIn ? .signUp : .signIn; message = ""
            } label: {
                Text(mode == .signIn ? "New player? Create an account" : "I already have an account").frame(maxWidth: .infinity)
            }
            .buttonStyle(.jag(.jagBlue, prominent: false))
            if mode == .signUp {
                Text("By creating an account you agree to the chat rules and privacy policy. No bullying, threats or inappropriate messages: accounts that break the rules are removed. Under 13? Ask a parent to email Coach Steve instead.")
                    .font(.jagBody(12)).foregroundStyle(Color.jagMute).multilineTextAlignment(.center)
            }
            Link("Privacy Policy and Chat Rules", destination: Legal.privacy).font(.jagBody(12.5))
            Text(message).font(.jagBody(13)).foregroundStyle(Color.jagGold).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 18)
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
            } catch let e as AccountExistsError {
                mode = .signIn; password = ""; message = e.localizedDescription
            } catch {
                let m = error.localizedDescription
                message = m.localizedCaseInsensitiveContains("confirm") ? "Coach Steve hasn't approved this account yet. Try again after he does." : m
            }
        }
    }
}

struct Logo: View {
    var body: some View {
        if let img = Platform.image(named: "jae-logo") {
            Image(platformImage: img).resizable().scaledToFit().clipShape(Circle())
                .overlay(Circle().stroke(Color.jagPink.opacity(0.7), lineWidth: 1.5))
        } else {
            Image(systemName: "pawprint.circle.fill").resizable().scaledToFit().foregroundStyle(Color.jagPink)
        }
    }
}
