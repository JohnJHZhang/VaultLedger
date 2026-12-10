import SwiftUI
import AppKit

struct SecurityView: View {
    @EnvironmentObject var store: AppStore

    @State private var oldPwd = ""
    @State private var newPwd = ""
    @State private var confirmPwd = ""
    @State private var message: String?
    @State private var messageIsError = false
    @State private var confirmWipe = false
    @State private var confirmDelete = false

    private var meta: AccountMeta? { store.session?.meta }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    accountCard
                    cryptoCard
                }
                HStack(alignment: .top, spacing: 14) {
                    passwordCard
                    dangerCard
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    // MARK: account

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(Theme.brandGradient)
                    Text(String((meta?.name ?? "?").prefix(1)).uppercased())
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 2) {
                    Text(meta?.name ?? "—")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("创建于 " + (meta.map { Fmt.dayFull.string(from: $0.createdAt) } ?? "—"))
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.inkFaint)
                }
                Spacer()
                TagChip(text: "已解锁", tint: Theme.ok)
            }

            Divider().overlay(Theme.lineSoft)

            infoRow("加密算法", VaultCrypto.algorithmLabel, mono: true)
            infoRow("密钥派生", VaultCrypto.kdfLabel, mono: true)
            infoRow("密钥指纹", store.keyFingerprint, mono: true)
            infoRow("密文记录", "\(store.vaultStats.records) 条", mono: true)
            infoRow("数据库体积", ByteCountFormatter.string(fromByteCount: store.vaultStats.bytes, countStyle: .file), mono: true)

            HStack(spacing: 6) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.inkFaint)
                Text(store.storagePath)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Theme.inkFaint)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: store.storagePath)])
                }
                .buttonStyle(.plain)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.blue)
            }
        }
        .card(padding: 18)
        .frame(maxWidth: .infinity)
    }

    private func infoRow(_ k: String, _ v: String, mono: Bool = false) -> some View {
        HStack {
            Text(k)
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.inkFaint)
                .frame(width: 76, alignment: .leading)
            Text(v)
                .font(.system(size: 10.5, weight: .medium, design: mono ? .monospaced : .default))
                .foregroundStyle(Theme.ink2)
                .textSelection(.enabled)
            Spacer()
        }
    }

    // MARK: crypto explain

    private var cryptoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.blue)
                Text("加密架构")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }

            bullet("字段级整包加密", "每条流水 / 预算 / 债务序列化为 JSON 后整体 AES-256-GCM 加密，随机 96-bit nonce，落库仅存密文 BLOB。")
            bullet("口令不落盘", "密码经 PBKDF2-HMAC-SHA512（210,000 次迭代 + 16 字节随机盐）派生出 256-bit 密钥，仅驻留内存。")
            bullet("账户隔离", "每个账户独立盐值与密钥，同一台机器上的账本互不可解密。")
            bullet("完整性校验", "GCM 认证标签确保密文未被篡改，任何改动都会导致解密失败。")
            bullet("密钥轮换", "修改密码时重新派生密钥，并对全部记录逐条重新加密。")

            HStack(spacing: 6) {
                Circle().fill(Theme.ok).frame(width: 5, height: 5)
                Text("当前状态：全部记录均已加密存储")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .card(padding: 18)
        .frame(maxWidth: .infinity)
    }

    private func bullet(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.blue.opacity(0.7))
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.system(size: 9.8))
                    .foregroundStyle(Theme.inkSoft)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: password

    private var passwordCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "key.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.blue)
                Text("修改密码")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            Text("修改后会重新生成盐值，并用新密钥加密全部 \(store.vaultStats.records) 条记录。")
                .font(.system(size: 9.8))
                .foregroundStyle(Theme.inkFaint)
                .fixedSize(horizontal: false, vertical: true)

            SecureField("原密码", text: $oldPwd).fieldBox(height: 34)
            SecureField("新密码（至少 6 位）", text: $newPwd).fieldBox(height: 34)
            SecureField("确认新密码", text: $confirmPwd).fieldBox(height: 34)

            if let message {
                Text(message)
                    .font(.system(size: 10))
                    .foregroundStyle(messageIsError ? Theme.warn : Theme.ok)
            }

            Button {
                change()
            } label: {
                Label("重新加密并更新密码", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(PrimaryButtonStyle(fullWidth: true, height: 34))
            .disabled(oldPwd.isEmpty || newPwd.isEmpty || confirmPwd.isEmpty)
        }
        .card(padding: 18)
        .frame(maxWidth: .infinity)
    }

    private func change() {
        message = nil
        guard newPwd == confirmPwd else {
            messageIsError = true
            message = "两次输入的新密码不一致"
            return
        }
        do {
            try store.changePassword(old: oldPwd, new: newPwd)
            messageIsError = false
            message = "密码已更新，全部记录已用新密钥重新加密"
            oldPwd = ""; newPwd = ""; confirmPwd = ""
        } catch {
            messageIsError = true
            message = error.localizedDescription
        }
    }

    // MARK: danger

    private var dangerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.warn)
                Text("账户与数据")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }

            actionRow("立即锁定", "清除内存中的密钥与明文数据", "lock.fill") {
                store.lock()
            }
            actionRow("清空本账户数据", "删除全部流水、预算与债务记录", "trash.fill") {
                confirmWipe = true
            }
            actionRow("删除账户", "连同密文数据库一并移除", "person.crop.circle.badge.xmark") {
                confirmDelete = true
            }

            Text("删除操作不可撤销，建议先在「数据导出」中保存一份 Excel 备份。")
                .font(.system(size: 9.3))
                .foregroundStyle(Theme.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 18)
        .frame(maxWidth: .infinity)
        .alert("确认清空当前账户的全部数据？", isPresented: $confirmWipe) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                if let meta = store.session?.meta { wipe(meta) }
            }
        } message: {
            Text("此操作会永久删除本账户所有加密记录，且无法恢复。")
        }
        .alert("确认删除账户「\(meta?.name ?? "")」？", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                if let meta { store.deleteAccount(meta) }
            }
        } message: {
            Text("账户与其密文数据库将被移除，无法恢复。")
        }
    }

    private func wipe(_ meta: AccountMeta) {
        for e in store.entries { store.deleteEntry(e) }
        for b in store.budgets { store.deleteBudget(b) }
        for d in store.debts { store.deleteDebt(d) }
        store.notifyInline("本账户数据已清空")
    }

    private func actionRow(_ title: String, _ detail: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                IconBadge(symbol: icon, tint: Theme.warn, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Text(detail)
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.inkFaint)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.inkFaint)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0xF8FBFF)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
