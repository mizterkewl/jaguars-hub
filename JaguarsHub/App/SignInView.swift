import SwiftUI

/// The coach's sign-in. Everyone else uses the app without an account.
struct SignInView: View {
    @EnvironmentObject var hub: HubStore
    @State private var email = ""
    @State private var password = ""
    @State private var message = ""
    @State private var busy = false

    var body: some View {
        ZStack {
            JagBackground()
            VStack(spacing: 18) {
                Logo().frame(width: 104, height: 104).neon(.jagPink, radius: 22)
                form
            }
            .padding(30)
            .frame(maxWidth: 410)
            .background(Color(light: 0xE9EDF5, dark: 0x0F111A), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.jagPink, lineWidth: 1))
            .glow(color: .jagPink.opacity(0.35), radius: 40)
            .padding(.horizontal, 18)
        }
    }

    var form: some View {
        VStack(spacing: 12) {
            Text("COACH SIGN IN").font(.jagDisplay(24)).foregroundStyle(Color.jagPink).neon()
            Text("For the coach, to update team information. Players and families don't need an account.")
                .multilineTextAlignment(.center).font(.jagBody(13.5)).foregroundStyle(Color.jagMute)
            VStack(spacing: 10) {
                TextField("Email", text: $email).textContentType(.username).jagField()
                SecureField("Password", text: $password).textContentType(.password).jagField()
                    .onSubmit(go)
            }
            .padding(.top, 4)
            Button(action: go) { Text("Sign In").frame(maxWidth: .infinity) }
                .buttonStyle(.jagProminent).keyboardShortcut(.defaultAction).disabled(busy)
            Link("Privacy Policy", destination: Legal.privacy).font(.jagBody(12.5))
            Text(message).font(.jagBody(13)).foregroundStyle(Color.jagGold).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 18)
        }
    }

    func go() {
        let e = email.trimmingCharacters(in: .whitespaces)
        guard !e.isEmpty, !password.isEmpty else { message = "Enter your email and password."; return }
        busy = true; message = "Signing in…"
        Task {
            defer { busy = false }
            do {
                try await hub.signIn(email: e, password: password)
                message = ""; password = ""
            } catch { message = error.localizedDescription }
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
