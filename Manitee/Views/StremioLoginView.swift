//
//  StremioLoginView.swift
//  Manitee
//

import SwiftUI

struct StremioLoginView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var stremio: StremioStore
    @State private var email = ""
    @State private var password = ""
    @State private var isSigningIn = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    private enum Field {
        case email, password
    }

    private var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty && !isSigningIn
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .focused($focus, equals: .password)
                } header: {
                    Text("Stremio account")
                } footer: {
                    Text("Your password is sent only to Stremio and is never stored on this device.")
                }

                Section {
                    Button {
                        signIn()
                    } label: {
                        HStack {
                            if isSigningIn {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(isSigningIn ? "Signing in…" : "Sign in")
                        }
                    }
                    .disabled(!canSignIn)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Stremio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .interactiveDismissDisabled(isSigningIn)
            .onAppear { focus = .email }
        }
    }

    private func signIn() {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        errorMessage = nil
        isSigningIn = true
        Task { @MainActor in
            do {
                try await stremio.signIn(email: address, password: password)
                password = ""
                isSigningIn = false
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSigningIn = false
            }
        }
    }
}
