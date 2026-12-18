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
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("登录青岑音乐").font(.system(size: 22, weight: .bold)).foregroundColor(T.text)
                        Text("填 token 和 userid 就行，登录态只存本机，不同步任何数据到服务器。")
                            .font(.system(size: 12)).foregroundColor(T.dim)
                    }
                    .padding(.top, 10)

                    field("token", text: $token, secure: true)
                    field("userid", text: $userid, secure: false)
                    field("接口地址", text: $base, secure: false)

                    if !err.isEmpty {
                        Text(err).font(.system(size: 12)).foregroundColor(.red)
                    }

                    Button {
                        doLogin()
                    } label: {
                        HStack {
                            if busy { ProgressView().tint(.white) }
                            Text(busy ? "登录中…" : "登录").font(.system(size: 16, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(T.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundColor(.white)
                    }
                    .disabled(busy)

                    Button("先逛逛（不登录）") { dismiss() }
                        .font(.system(size: 13)).foregroundColor(T.dim)
                        .frame(maxWidth: .infinity)

                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 20)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }.foregroundColor(T.dim)
                }
            }
        }
        .onAppear {
            base = store.baseUrl
            userid = store.userId
        }
    }

    private func field(_ title: String, text: Binding<String>, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12)).foregroundColor(T.dim)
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
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(T.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundColor(T.text)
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
