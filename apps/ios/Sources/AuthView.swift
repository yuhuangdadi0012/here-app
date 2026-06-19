import SwiftUI

struct AuthView: View {
    @EnvironmentObject private var session: AppSession
    @State private var mode: Mode = .register
    @State private var email = ""
    @State private var nickname = ""
    @State private var password = ""
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.03, green: 0.25, blue: 0.29), Color(red: 0.08, green: 0.53, blue: 0.47), Color(red: 0.97, green: 0.60, blue: 0.30)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Spacer(minLength: 48)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Here")
                            .font(.system(size: 56, weight: .black, design: .rounded))
                        Text("让每一段回忆，都有一个真实的位置。")
                            .font(.title3.weight(.medium))
                    }
                    .foregroundStyle(.white)

                    VStack(spacing: 16) {
                        Picker("账号操作", selection: $mode) {
                            ForEach(Mode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        TextField("邮箱", text: $email)
                            .textContentType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                            .textFieldStyle(HereTextFieldStyle())

                        if mode == .register {
                            TextField("昵称", text: $nickname)
                                .textContentType(.nickname)
                                .textFieldStyle(HereTextFieldStyle())
                        }

                        SecureField("密码（至少 8 位）", text: $password)
                            .textContentType(mode == .register ? .newPassword : .password)
                            .textFieldStyle(HereTextFieldStyle())

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            Task { await submit() }
                        } label: {
                            Group {
                                if session.isBusy { ProgressView().tint(.white) }
                                else { Text(mode.actionTitle).fontWeight(.bold) }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.03, green: 0.34, blue: 0.35))
                        .disabled(!canSubmit || session.isBusy)
                    }
                    .padding(22)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                }
                .padding(24)
            }
        }
    }

    private var canSubmit: Bool {
        email.contains("@") && password.count >= 8 && (mode == .login || !nickname.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    @MainActor
    private func submit() async {
        errorMessage = nil
        do {
            if mode == .login {
                try await session.login(email: email, password: password)
            } else {
                try await session.register(email: email, nickname: nickname, password: password)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private enum Mode: String, CaseIterable, Identifiable {
        case register
        case login

        var id: String { rawValue }
        var title: String { self == .register ? "创建账号" : "登录" }
        var actionTitle: String { self == .register ? "开始使用 Here" : "回到 Here" }
    }
}

private struct HereTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.horizontal, 16)
            .frame(height: 50)
            .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
