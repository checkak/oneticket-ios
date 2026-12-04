import SwiftUI

// MARK: - 登录：① 内置网页登录（crld.caiyicloud.com 就是 H5 入口）② 粘贴 cURL
struct LoginView: View {
    @EnvironmentObject var store: AppStore
    @State private var curlText = ""
    @State private var showWeb = false
    @State private var webURL = "https://crld.caiyicloud.com/"

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("当前登录状态")) {
                    if store.auth.isLogged {
                        Text("✅ 已登录").foregroundColor(.green)
                        Text(store.auth.token.prefix(48) + "...")
                            .font(.footnote).foregroundColor(.secondary)
                        Button("清空登录") {
                            store.auth = Auth()
                            store.save()
                        }.foregroundColor(.red)
                    } else {
                        Text("未登录：点下面用网页登录，或粘贴 cURL")
                            .foregroundColor(.secondary)
                    }
                }

                Section(header: Text("① 网页登录（推荐，同源直连网关）")) {
                    TextField("登录页 URL", text: $webURL)
                        .font(.footnote)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    Button("打开网页登录并自动抓取") { showWeb = true }
                    Text("""
                    https://crld.caiyicloud.com/ 就是壹票达 H5，
                    和网关同一个域名，登录后 hook 直接拿 access-token + cookie。
                    支持手机号+短信验证码登录。
                    """)
                    .font(.caption).foregroundColor(.secondary)
                }

                Section(header: Text("② 粘贴 cURL（备用）")) {
                    TextEditor(text: $curlText)
                        .frame(minHeight: 120)
                        .font(.system(.footnote, design: .monospaced))
                    Button("解析并保存登录") {
                        if !store.importCurl(curlText) {
                            store.log("解析失败：没找到 access-token")
                        }
                    }
                }
            }
            .navigationTitle("登录")
            .sheet(isPresented: $showWeb) {
                WebLoginView(url: webURL).environmentObject(store)
            }
        }
    }
}

// MARK: - 内置 WebView 登录：hook fetch/XHR 抓 access-token
struct WebLoginView: View {
    let url: String
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("关闭") { dismiss() }
                Spacer()
                Text("登录").bold()
                Spacer()
                Button("完成") { dismiss() }
            }
            .padding()
            WebView(url: url) { token, cookie in
                if !token.isEmpty {
                    store.auth.token = token
                    if !cookie.isEmpty { store.auth.cookie = cookie }
                    store.save()
                    store.log("网页登录成功，已捕获 access-token（\(token.count) 字符）")
                    dismiss()
                }
            }
        }
    }
}
