import SwiftUI

struct LoginView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var token = ""
    @State private var userid = ""
    @State private var base = ""
    @State private var busy = false
    @State private var err = ""

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 22) {
                    brand
                    form
                    submit
                    Spacer(minLength: 10)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { dismiss() } label: {
                        Text("关闭")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(T.dim)
                            .padding(.horizontal, 13)
                            .frame(height: 30)
                            .background(T.fill, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onAppear {
            base = store.baseUrl
            userid = store.userId
        }
    }

    // MARK: 品牌区

    private var brand: some View {
        VStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(T.brandGradient)
                .frame(width: 74, height: 74)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(.white)
                )
                .shadow(color: T.accent.opacity(0.35), radius: 18, y: 8)

            Text("青岑音乐")
                .font(.system(size: 24, weight: .heavy))
                .foregroundColor(T.text)

            Text("填 token 和 userid 就能登录，登录态只存本机")
                .font(.system(size: 12.5))
                .foregroundColor(T.sub)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 10)
    }

    // MARK: 表单

    private var form: some View {
        VStack(spacing: 14) {
            field("token", text: $token, secure: true, icon: "key.fill")
            field("userid", text: $userid, secure: false, icon: "person.fill")
            field("接口地址", text: $base, secure: false, icon: "link")

            if !err.isEmpty {
                Text(err)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0xFF6B6B))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .kCard(T.r.card)
    }

    private func field(_ title: String, text: Binding<String>, secure: Bool, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: icon)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(T.sub)
            Group {
                if secure {
                    SecureField("", text: text)
                } else {
                    TextField("", text: text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(size: 14))
            .padding(.horizontal, 13)
            .frame(height: 44)
            .background(T.fill, in: RoundedRectangle(cornerRadius: T.r.chip, style: .continuous))
            .foregroundColor(T.text)
        }
    }

    // MARK: 提交

    private var submit: some View {
        VStack(spacing: 12) {
            Button { doLogin() } label: {
                HStack(spacing: 8) {
                    if busy { ProgressView().tint(.white) }
                    Text(busy ? "登录中…" : "登录")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(T.brandGradient, in: Capsule())
                .shadow(color: T.accent.opacity(0.28), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .disabled(busy)

            Button("先逛逛，不登录") { dismiss() }
                .font(.system(size: 13))
                .foregroundColor(T.dim)
        }
    }

    private func doLogin() {
        err = ""
        let b = base.trimmingCharacters(in: .whitespaces)
        if !b.isEmpty { store.baseUrl = b }
        guard !token.isEmpty, !userid.isEmpty else {
            err = "token 和 userid 都要填"
            return
        }
        busy = true
        Api.shared.login(token: token.trimmingCharacters(in: .whitespaces),
                         userid: userid.trimmingCharacters(in: .whitespaces)) { ok, msg in
            busy = false
            if ok {
                dismiss()
            } else {
                err = msg
            }
        }
    }
}
