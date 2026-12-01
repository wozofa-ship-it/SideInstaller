import SwiftUI

/// F-1/F-2 (0.9.179): the certificate choice shared by the self-update
/// and the share-in install — one component, not two. The sheet asks
/// which certificate signs the IPA before anything installs, and the
/// choice itself says what each one does to the Bundle ID, so the
/// duplicate-icon surprise (personal-ID signing rewrites the ID to
/// "original ID.team ID") is visible before the tap, not after.
/// The renewal iron rule is untouched: this only picks how an install
/// is signed, never which team a renewal touches.
struct SigningChoiceRequest: Identifiable {
    let id = UUID()
    /// The staged IPA to hand to the enterprise signing page.
    let ipaURL: URL
}

/// The choice sheet itself: two signing rows with their Bundle ID
/// consequences, plus Cancel. No state of its own — the caller owns
/// what happens on a choice.
struct CertificateChoiceSheet: View {
    var onChoose: (CZFSignIdentity) -> Void
    var onCancel: () -> Void
    /// 0.9.197: true when the sheet picks how a self-update signs (About /
    /// Install banner) — the sheet then says up front that the app quits
    /// once while updating. Share-in installs keep the default: no note.
    var isSelfUpdate: Bool = false

    @Environment(Engine.self) private var engine
    /// P1-2 (0.9.186): the signing account picker, same store as the
    /// install page — the Apple ID choice below signs as the account
    /// picked here, not whatever Settings last had active.
    @EnvironmentObject private var accounts: AccountStore
    /// 0.9.198 F-1: the Apple ID row's certificate expiry — the sheet
    /// lives under RootView, which injects CertManager as an
    /// environment object (RootView.swift:306).
    @EnvironmentObject private var certManager: CertManager

    @State private var switchingAccount = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    choiceRow(
                        identity: .enterprise,
                        systemImage: "checkmark.seal",
                        title: L("企业证书"),
                        detail: L("Enterprise signing keeps the Bundle ID unchanged."))
                    choiceRow(
                        identity: .appleID,
                        systemImage: "person.crop.circle",
                        title: L("Apple ID"),
                        detail: L("Apple ID signing changes the Bundle ID to “original ID.team ID”, so it installs as a second icon."),
                        note: appleIDCertExpiryNote?.text,
                        noteIsAlert: appleIDCertExpiryNote?.isAlert ?? false)
                    .disabled(switchingAccount)
                } footer: {
                    if isSelfUpdate {
                        Text(L("The app will quit once while updating — that's normal. Reopen it afterwards and you'll be on the new version."))
                    }
                }
                if !accounts.accounts.isEmpty {
                    Section {
                        accountPicker
                        if let team = accounts.team(for: engine.normalizedAppleID) {
                            LabeledContent(L("Team"), value: team.label)
                        }
                    } header: {
                        Text(L("Apple ID"))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(L("Choose how to sign"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancel"), action: onCancel)
                }
            }
        }
        .task { @MainActor in certManager.ensureLoaded {} }
    }

    private var accountPicker: some View {
        Menu {
            ForEach(accounts.accounts) { account in
                Button { Task { await pickSigningAccount(account) } } label: {
                    if accounts.isActive(account) {
                        Label(account.appleID, systemImage: "checkmark")
                    } else {
                        Text(account.appleID)
                    }
                }
            }
        } label: {
            LabeledContent {
                if switchingAccount {
                    ProgressView().controlSize(.small)
                } else {
                    Text(accounts.active?.appleID ?? L("Add Apple ID"))
                        .truncationMode(.middle)
                        .lineLimit(1)
                }
            } label: {
                Text(L("签名账号")).foregroundStyle(.primary)
            }
        }
        .disabled(switchingAccount)
    }

    /// 0.9.198 F-1: the Apple ID row signs with this Apple ID's
    /// certificate — show its expiry before the tap, so an expired
    /// cert is visible here instead of failing mid-install. Soonest
    /// expiring first (CertManager.sortedByExpiry); nothing shown
    /// while the list hasn't loaded or no cert carries an expiry.
    /// Expired only warns — the choice stays tappable, this never
    /// blocks a signing method (renewal iron rule untouched).
    private var appleIDCertExpiryNote: (text: String, isAlert: Bool)? {
        guard let cert = CertManager.sortedByExpiry(certManager.certs).first(where: { $0.expiresAt != nil }),
              let expiry = cert.expiresAt else { return nil }
        return (L("Expiry date") + ": " + expiryLabel(expiry), cert.isExpired)
    }

    /// CertsView.expiryLabel 同款算法（自然日对齐，见 S7）：同一到期
    /// 日在两页说法一致。只改日期显示，不动 ID 签名/续签逻辑。
    private func expiryLabel(_ expiry: Date) -> String {
        let date = expiry.formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted)
                .locale(Localizer.locale))
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day],
            from: calendar.startOfDay(for: Date()),
            to: calendar.startOfDay(for: expiry)).day ?? 0
        if days < 0 { return L("%@（已过期）", date) }
        if days == 0 { return L("%@（今天到期）", date) }
        return L("%@（剩 %d 天）", date, days)
    }

    /// ContentView.pickInstallAccount 同款：切账号并等旧会话释放完，
    /// 再让下面的 Apple ID 选择去跑管线，否则管线可能沿用旧会话、
    /// 用错账号签名。企业证书路不用 Apple ID，不受影响。
    @MainActor
    private func pickSigningAccount(_ account: SavedAccount) async {
        guard !switchingAccount, !accounts.isActive(account) else { return }
        switchingAccount = true
        defer { switchingAccount = false }
        accounts.activate(account)
        await engine.dropSignSession()
        engine.log("Signing choice: signing account switched to \(account.normalized).")
    }

    private func choiceRow(identity: CZFSignIdentity, systemImage: String, title: String, detail: String, note: String? = nil, noteIsAlert: Bool = false) -> some View {
        Button { onChoose(identity) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(noteIsAlert ? Theme.negative : Theme.muted)
                    }
                }
                Spacer(minLength: 4)
                if identity == CZFSignIdentity.stored {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(identity == CZFSignIdentity.stored ? .isSelected : [])
    }
}

/// F-1 (0.9.179): the self-update choice shared by AboutView's version
/// pill and the Install banner — one handler, not two. The identity is
/// remembered (B-2) either way; Apple ID runs the existing pipeline,
/// enterprise downloads the verified IPA and hands it to the signing
/// page via `CertWorkspace`.
@MainActor
func chooseSelfUpdateIdentity(
    _ identity: CZFSignIdentity,
    updateChecker: UpdateChecker,
    certWorkspace: CertWorkspace
) {
    identity.store()
    switch identity {
    case .appleID:
        updateChecker.startSelfUpdate()
    case .enterprise:
        updateChecker.startSelfUpdateEnterprise { url in
            certWorkspace.selectedIPA = url
            certWorkspace.openEnterpriseSign = true
        }
    }
}

/// F-2 (0.9.179): hosts the share-in certificate choice sheet on
/// RootView — a separate modifier (SourcesBadgeRecountModifier 同款)
/// so `RootView.body` doesn't grow another long chain for the
/// compiler to type-check.
struct SigningChoiceSheetModifier: ViewModifier {
    @Environment(Engine.self) private var engine
    @EnvironmentObject private var certWorkspace: CertWorkspace

    /// 0.9.193: 点下的选择先存这里，等 sheet 真正消失后
    /// （onDismiss）再跑后续动作，见 `choose`。
    @State private var deferredChoice: DeferredSigningChoice?

    func body(content: Content) -> some View {
        content.sheet(item: Bindable(engine).pendingSigningChoice, onDismiss: { runDeferredChoice() }) { request in
            CertificateChoiceSheet(
                onChoose: { choose($0, request: request) },
                onCancel: { engine.pendingSigningChoice = nil }
            )
        }
    }

    /// F-2 (0.9.179): the share-in choice. Apple ID runs the existing
    /// one-click pipeline on the staged import; enterprise hands the
    /// staged IPA to the signing page. The identity is remembered
    /// (B-2) either way; the request is cleared first, so the sheet
    /// is gone before the Install sheet / signing page comes forward.
    ///
    /// 0.9.193: "cleared first" was not enough — the follow-up ran in
    /// the same transaction as the dismiss (enterprise: dismiss + 切
    /// 设置 tab + NavigationLink 推入；Apple ID: dismiss + 全屏
    /// cover present)，present/push 与 dismiss 撞在同一个事务里，
    /// UIKit 直接 trap，闪退回主屏幕，下一屏永远画不出来。整条链
    /// 无强制解包，崩的就是这个竞态。所以 `choose` 现在只记下选择
    /// 并清掉请求，后续动作推迟到 sheet 真正消失后的 onDismiss
    /// （`runDeferredChoice`）再跑；两条路都串行化，视频看不出
    /// 点了哪个，不能只修一条。语义不变。
    private func choose(_ identity: CZFSignIdentity, request: SigningChoiceRequest) {
        deferredChoice = DeferredSigningChoice(identity: identity, ipaURL: request.ipaURL)
        engine.pendingSigningChoice = nil
        identity.store()
    }

    /// 0.9.193: `choose` 的后半段，从 sheet 的 onDismiss 跑——这时
    /// sheet 已真正消失，后面的 present/push 不再与 dismiss 同事务。
    /// 取消（onCancel / 下滑）时没有攒下的选择，直接 no-op。
    /// 语义与修前逐行一致：Apple ID 开安装页跑一键管线，企业路把
    /// 暂存 IPA 交给签名页；只换了时机，不改签名逻辑本身。
    private func runDeferredChoice() {
        guard let deferred = deferredChoice else { return }
        deferredChoice = nil
        switch deferred.identity {
        case .appleID:
            engine.installSource = .custom
            engine.sharedIPAReady = true
            engine.runOneClick()
        case .enterprise:
            certWorkspace.selectedIPA = deferred.ipaURL
            certWorkspace.openEnterpriseSign = true
        }
    }
}

/// 0.9.193: 点下时攒着、sheet 消失后才跑的选择（见上）。
private struct DeferredSigningChoice {
    let identity: CZFSignIdentity
    let ipaURL: URL
}
