import SwiftUI

struct LockView: View {
    @ObservedObject var vault: Vault
    var onReset: () -> Void

    @State private var password = ""
    @State private var confirm = ""
    @State private var error = ""
    @State private var confirmReset = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 36))
                    .foregroundColor(.gray)
                    .padding(.bottom, 8)

                if vault.hasPassword {
                    unlockForm
                } else {
                    setupForm
                }
            }
            .padding(.horizontal, 32)
        }
        .confirmationDialog("Erase the gallery?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Erase everything and reset", role: .destructive) {
                onReset()
                vault.reset()
                clear()
            }
        } message: {
            Text("This deletes every video and photo in the gallery and removes the password.")
        }
    }

    // MARK: Forms

    private var unlockForm: some View {
        VStack(spacing: 16) {
            Text("Gallery locked")
                .font(.title3.bold())
                .foregroundColor(.white)

            field("Password", text: $password)

            if !error.isEmpty {
                Text(error)
                    .font(.footnote)
                    .foregroundColor(Color.red.opacity(0.8))
            }

            primary("Unlock") {
                if vault.unlock(with: password) {
                    clear()
                } else {
                    error = "Wrong password"
                    password = ""
                }
            }

            Button("Use Face ID") { vault.authenticateIfNeeded() }
                .foregroundColor(.gray)

            Button("Forgot password?") { confirmReset = true }
                .font(.footnote)
                .foregroundColor(Color.gray.opacity(0.7))
                .padding(.top, 8)
        }
    }

    private var setupForm: some View {
        VStack(spacing: 16) {
            Text("Set a gallery password")
                .font(.title3.bold())
                .foregroundColor(.white)

            Text("You’ll use it, or Face ID, to open this gallery.")
                .font(.footnote)
                .foregroundColor(.gray)

            field("Password (at least 4 characters)", text: $password)
            field("Repeat password", text: $confirm)

            if !confirm.isEmpty && confirm != password {
                Text("Passwords don’t match")
                    .font(.footnote)
                    .foregroundColor(Color.red.opacity(0.8))
            }

            primary("Save password", enabled: password.count >= 4 && password == confirm) {
                vault.setPassword(password)
                clear()
            }

            Text("If you forget it, the only way back in is to erase the gallery.")
                .font(.caption)
                .foregroundColor(Color.gray.opacity(0.7))
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Pieces

    private func field(_ title: String, text: Binding<String>) -> some View {
        SecureField(title, text: text)
            .textInputAutocapitalization(.never)
            .padding(12)
            .background(Color(white: 0.14))
            .cornerRadius(10)
            .foregroundColor(.white)
    }

    private func primary(_ title: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(enabled ? Color.white : Color(white: 0.25))
                .foregroundColor(.black)
                .cornerRadius(10)
        }
        .disabled(!enabled)
    }

    private func clear() {
        password = ""
        confirm = ""
        error = ""
    }
}
