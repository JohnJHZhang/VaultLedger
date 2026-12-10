import SwiftUI

struct AuthView: View {
    @EnvironmentObject var store: AppStore

    enum Mode { case login, register }

    @State private var mode: Mode = .login
    @State private var name = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var selectedAccount: UUID?
    @State private var error: String?
    @State private var seedDemo = false
    @State private var working = false
    @FocusState private var focus: Field?
    private enum Field { case name, password, confirm }

    private var currentAccount: AccountMeta? {
        store.accounts.first { $0.id == selectedAccount } ?? store.accounts.first
    }

    var body: some View {
        HStack(spacing: 0) {
            brandPanel
                .frame(width: 468)
            formPanel
                .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 1000, minHeight: 660)
        .background(Theme.canvas)
        .onAppear {
            if store.accounts.isEmpty { mode = .register }
            selectedAccount = store.accounts.first?.id
            focus = store.accounts.isEmpty ? .name : .password
        }
    }

    // MARK: brand side

    private var brandPanel: some View {
        ZStack {
            // 与图标同一套信任蓝：左下深、右上亮
            LinearGradient(colors: [Color(hex: 0x050E24), Color(hex: 0x0C255E),
                                    Color(hex: 0x1945C8), Color(hex: 0x2C74F2)],
                           startPoint: .bottomLeading, endPoint: .topTrailing)

            TechGrid()
                .stroke(Color.white.opacity(0.055), lineWidth: 0.6)

            Circle()
                .fill(RadialGradient(colors: [Theme.accentCyan.opacity(0.34), .clear],
                                     center: .center, startRadius: 8, endRadius: 240))
                .frame(width: 460, height: 460)
                .offset(x: 130, y: -150)
                .blur(radius: 18)

            Circle()
                .fill(RadialGradient(colors: [Theme.blue.opacity(0.45), .clear],
                                     center: .center, startRadius: 4, endRadius: 200))
                .frame(width: 380, height: 380)
                .offset(x: -140, y: 210)
                .blur(radius: 22)

            VStack(alignment: .leading, spacing: 0) {
                BrandLockup(size: 48,
                            titleColor: .white,
                            subtitleColor: Color.white.opacity(0.62))
                    .padding(.bottom, 46)

                Text("你的每一笔账，\n只属于你自己。")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineSpacing(6)

                Text("本地 SQLite 数据库全字段 AES-256-GCM 加密存储，密码派生密钥 PBKDF2-HMAC-SHA512（210,000 次迭代），数据不出本机。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.white.opacity(0.66))
                    .lineSpacing(5)
                    .padding(.top, 16)
                    .frame(width: 330, alignment: .leading)

                VStack(alignment: .leading, spacing: 12) {
                    feature("lock.shield.fill", "全字段加密", "流水 / 预算 / 债务均为密文 BLOB")
                    feature("person.2.badge.key.fill", "独立账户隔离", "每个账户独立盐值与密钥")
                    feature("wifi.slash", "零联网", "无云端、无遥测、无账号体系")
                }
                .padding(.top, 38)

                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.sky)
                    Text("AES-256-GCM · PBKDF2 · 本地优先")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .padding(.bottom, 12)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.authorID)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.42))
                    Text("版本 \(store.appVersion)")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.3))
                }
            }
            .padding(.horizontal, 46)
            .padding(.top, 62)
            .padding(.bottom, 26)
        }
        .clipShape(Rectangle())
    }

    private func feature(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.9))
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
        }
    }

    // MARK: form side

    private var formPanel: some View {
        VStack {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {

                Text(mode == .login ? "登录加密账本" : "创建新账户")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(mode == .login
                     ? "选择账户并输入密码，密钥仅在内存中短暂驻留。"
                     : "账户名称用于区分数据，密码用于派生 AES-256 密钥。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)

                if mode == .login && !store.accounts.isEmpty {
                    accountPicker
                        .padding(.top, 20)
                }

                if mode == .register {
                    label("账户名称").padding(.top, 20)
                    TextField("例如：John 的账本", text: $name)
                        .fieldBox(height: 40)
                        .focused($focus, equals: .name)
                        .onSubmit { focus = .password }
                        .padding(.top, 6)
                }

                label("密码").padding(.top, 14)
                SecureField(mode == .register ? "设置至少 6 位密码" : "输入账户密码", text: $password)
                    .fieldBox(height: 40)
                    .focused($focus, equals: .password)
                    .onSubmit { submit() }
                    .padding(.top, 6)

                if mode == .register {
                    label("确认密码").padding(.top, 14)
                    SecureField("再次输入密码", text: $confirm)
                        .fieldBox(height: 40)
                        .focused($focus, equals: .confirm)
                        .onSubmit { submit() }
                        .padding(.top, 6)

                    Toggle(isOn: $seedDemo) {
                        Text("载入示例数据以便快速体验")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.ink2)
                    }
                    .toggleStyle(.checkbox)
                    .padding(.top, 14)
                }

                if let error {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 10.5))
                        Text(error)
                            .font(.system(size: 11.5))
                    }
                    .foregroundStyle(Theme.warn)
                    .padding(.top, 12)
                    .transition(.opacity)
                }

                Button {
                    submit()
                } label: {
                    HStack(spacing: 7) {
                        if working {
                            ProgressView().controlSize(.small).tint(.white)
                        }
                        Text(working ? "正在派生密钥…" : (mode == .login ? "解锁账本" : "创建并进入"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true, height: 42))
                .disabled(working)
                .padding(.top, 22)

                HStack(spacing: 4) {
                    Text(mode == .login ? "还没有账户？" : "已有账户？")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.inkFaint)
                    Button(mode == .login ? "创建新账户" : "返回登录") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            mode = mode == .login ? .register : .login
                            error = nil
                            password = ""
                            confirm = ""
                        }
                        focus = mode == .login ? .password : .name
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.blue)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 16)

                Divider().overlay(Theme.line).padding(.top, 22)

                HStack(spacing: 6) {
                    Image(systemName: "cylinder.split.1x2.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.inkFaint)
                    Text("数据库：\(store.storagePath)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Theme.inkFaint)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.top, 12)
            }
            .padding(34)
            .frame(width: 396)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color(hex: 0x14305F).opacity(0.08), radius: 26, x: 0, y: 14)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
            Spacer(minLength: 0)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas)
    }

    private var accountPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("已加密账户")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Theme.inkFaint)
                .tracking(0.6)

            VStack(spacing: 6) {
                ForEach(store.accounts) { acc in
                    let active = (currentAccount?.id == acc.id)
                    Button {
                        selectedAccount = acc.id
                        error = nil
                        focus = .password
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(active ? Theme.brandGradient
                                          : LinearGradient(colors: [Color(hex: 0xE7EEF9), Color(hex: 0xE7EEF9)],
                                                           startPoint: .top, endPoint: .bottom))
                                Text(String(acc.name.prefix(1)).uppercased())
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(active ? .white : Theme.inkSoft)
                            }
                            .frame(width: 26, height: 26)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(acc.name)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.ink)
                                Text("创建于 " + Fmt.dayFull.string(from: acc.createdAt))
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(Theme.inkFaint)
                            }
                            Spacer()
                            Image(systemName: active ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 13))
                                .foregroundStyle(active ? Theme.blue : Theme.line)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(active ? Color(hex: 0xF2F7FF) : Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(active ? Theme.blue.opacity(0.35) : Theme.line, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.ink2)
    }

    // MARK: actions

    private func submit() {
        error = nil
        guard !working else { return }
        working = true
        let mode = self.mode
        let name = self.name
        let password = self.password
        let confirm = self.confirm
        let account = currentAccount
        let seed = self.seedDemo

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            defer { working = false }
            do {
                if mode == .login {
                    guard let account else {
                        throw VaultError.auth("请先创建账户")
                    }
                    try store.login(account: account, password: password)
                } else {
                    guard password == confirm else {
                        throw VaultError.auth("两次输入的密码不一致")
                    }
                    try store.createAccount(name: name, password: password)
                    if seed { store.seedDemoData() }
                }
            } catch {
                withAnimation(.easeOut(duration: 0.2)) {
                    self.error = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 背景网格

struct TechGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step: CGFloat = 26
        var x: CGFloat = 0
        while x <= rect.width {
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: x, y: rect.height))
            x += step
        }
        var y: CGFloat = 0
        while y <= rect.height {
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: rect.width, y: y))
            y += step
        }
        return p
    }
}
