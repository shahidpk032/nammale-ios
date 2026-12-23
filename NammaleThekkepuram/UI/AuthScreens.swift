import SwiftUI
import AuthenticationServices

// Port of ui/AuthScreens.kt: Welcome / sign-in, mandatory onboarding (also "My profile"), waiting for approval.

private struct GateColumn<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(spacing: 14) { content() }.padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.lavender.ignoresSafeArea())
    }
}

private struct BigLogo: View {
    var body: some View {
        VStack(spacing: 4) {
            Image("LogoFull").resizable().scaledToFit().frame(width: 230)
                .clipShape(RoundedRectangle(cornerRadius: 18)).accessibilityLabel(S.appName)
            Text(S.initiatedBy).font(.system(size: 13)).foregroundColor(.muted)
        }
    }
}


// =====================================================================================
// Welcome / sign-in: Continue with Google only (2.0.4: email + password and email-link sign-in removed).
// Invite links (web invite page or Firebase email invite link) only pre-fill the invite email for onboarding.
// =====================================================================================
struct WelcomeScreen: View {
    @EnvironmentObject var auth: AuthManager
    @State private var busy = false
    @State private var appleNonce = ""
    @State private var message: String? = nil

    private func attempt(_ block: @escaping () async -> AuthResult) {
        busy = true; message = nil
        launch {
            if case .fail(let m) = await block() { message = m }
            busy = false
        }
    }

    var body: some View {
        GateColumn {
            Spacer().frame(height: 36)
            BigLogo()
            GradientCard {
                VStack(spacing: 4) {
                    Text("Assalamu Alaikum").font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                    Text("Welcome to our Thekkepuram community in the UAE").foregroundColor(.white.opacity(0.9)).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity)
            }

            NtCard {
                PrimaryButton("Continue with Google", busy: busy) {
                    attempt { await auth.googleSignIn() }
                }
                // iPhone only (App Store rule 4.8): Apple's standard button, same size and shape as the Google button
                SignInWithAppleButton(.signIn) { req in
                    appleNonce = AppleNonce.make()
                    req.requestedScopes = [.fullName, .email]
                    req.nonce = AppleNonce.sha(appleNonce)
                } onCompletion: { result in
                    let nonce = appleNonce
                    attempt { await auth.appleSignIn(result, rawNonce: nonce) }
                }
                .signInWithAppleButtonStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
                .clipShape(Capsule())
                .disabled(busy)
                if let m = message {
                    Text(m).font(.system(size: 13)).foregroundColor(.urgentRed)
                }
                Divider().background(Color.line)
                Text("🛡  New members are approved by FCB Dubai admins").font(.system(size: 13)).foregroundColor(.muted)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
            Button("Privacy policy") { Outbound.openUrl(Links.privacy) }.font(.system(size: 13)).foregroundColor(.violet).padding(8)
        }
    }
}

// =====================================================================================
// Mandatory onboarding (also used as "My profile" from Settings)
// =====================================================================================
@MainActor
final class OnboardingModel: ObservableObject {
    @Published var p = UserProfile()
    @Published var code = "+971"
    @Published var number = ""
    @Published var businessTypeOther = ""
    @Published var customSkill = ""
    @Published var errors: [String: String] = [:]
    @Published var busy = false
    @Published var failure: String? = nil
    private var loaded = false

    func load(edit: Bool) {
        if loaded { return }
        loaded = true
        let email = (Graph.auth.currentUser?.email ?? "").lowercased()
        var base = edit ? Graph.me : (Session.shared.state.user ?? UserProfile())
        let phone = base.phone
        code = "+971"   // 2.9.5: members use a UAE mobile only
        let other = (!base.businessType.isBlank && !BUSINESS_TYPES.contains(base.businessType)) ? base.businessType : ""
        base.email = email
        base.fullName = base.fullName.ifBlank(Graph.auth.currentUser?.displayName ?? "")
        if !other.isBlank { base.businessType = "Other" }
        p = base
        number = phone.hasPrefix(code) ? String(phone.dropFirst(code.count)) : phone
        businessTypeOther = other
    }

    private func validate() -> (UserProfile, [String: String]) {
        var e: [String: String] = [:]
        let phone = Phone.normalise(number, defaultCode: code)
        if !(2...60).contains(p.fullName.trimmed.count) { e["fullName"] = "Enter your full name (2 to 60 characters)" }
        if p.houseName.isBlank { e["houseName"] = "Enter your Tharavad Name" }
        if p.profession.isBlank { e["profession"] = "Enter your profession" }
        if number.isBlank || !Phone.isValid(phone) { e["phone"] = "Enter a valid WhatsApp number" }
        // 2.9.5: sign-up and Profile edit both need a UAE mobile (admins exempt)
        else if !Graph.isAdmin && !PhoneRules295.isUaeMobile(number, code: code) { e["phone"] = PhoneRules295.uaeOnlyMessage }
        if !EMIRATES.contains(where: { $0.code == p.emirate }) { e["emirate"] = "Choose your emirate" }
        if p.area.isBlank { e["area"] = "Enter your area" }
        if p.workplace.isBlank { e["workplace"] = "Enter your workplace" }
        if p.gender != "female" && p.gender != "male" { e["gender"] = "Choose one" }
        let type = p.businessType == "Other" ? businessTypeOther.trimmed : p.businessType
        if p.hasBusiness {
            if p.businessName.isBlank { e["businessName"] = "Enter the business name" }
            if type.isBlank { e["businessType"] = "Choose the business type" }
        }
        var out = p; out.phone = phone; out.businessType = type
        return (out, e)
    }

    func submit(edit: Bool, onDone: @escaping () -> Void) {
        let (profile, errs) = validate()
        if !errs.isEmpty { errors = errs; failure = "Please fill in the marked fields."; return }
        errors = [:]; busy = true; failure = nil
        launch {
            do {
                if edit { try await Graph.users.updateProfile(profile) } else { try await Graph.users.submitOnboarding(profile) }
                Task { await Tharavads.saveNewIfMissing([profile.houseName, profile.fatherHouseName, profile.motherHouseName]) }
                self.busy = false
                onDone()
            } catch {
                self.busy = false
                self.failure = "Could not save: \(error.localizedDescription)"
            }
        }
    }
}

struct OnboardingScreen: View {
    let edit: Bool
    let onDone: () -> Void
    @EnvironmentObject var auth: AuthManager
    @StateObject private var vm = OnboardingModel()
    // 2.1.1: spouse link status from the saved profile
    @EnvironmentObject var session: Session
    @State private var linkStatus: SpouseLink? = nil

    private func bind(_ kp: WritableKeyPath<UserProfile, String>, _ max: Int) -> Binding<String> {
        Binding(get: { vm.p[keyPath: kp] }, set: { vm.p[keyPath: kp] = String($0.prefix(max)) })
    }

    @ViewBuilder private var form: some View {
        let inviteLocked = !edit && !Graph.local.pendingInviteEmail.isBlank
        // 2.1.1: profile completion bar (green fill) at the top of My profile
        if edit { ProfileCompletionCard(pct: vm.p.profilePercent) }
        if !edit {
            GradientCard {
                Text("Tell us about you").font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                Text("FCB Dubai admins use these details to approve your membership. Only you and the admins can see them.")
                    .font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
            }
        }
        NtCard {
            Field("Full name", bind(\.fullName, 60), error: vm.errors["fullName"])
            Field("Tharavad Name", bind(\.houseName, 60), error: vm.errors["houseName"])
            // 2.2.1: shared house list + "Did you mean ...?" spelling matcher
            HouseMatcher(typed: vm.p.houseName) { vm.p.houseName = String($0.prefix(60)) }
            Field("Profession", bind(\.profession, 60), error: vm.errors["profession"])
            HStack(alignment: .top, spacing: 8) {
                Dropdown(label: "Code", value: "+971", options: ["+971"]) { _ in }.frame(width: 110)   // 2.9.5: UAE only
                Field("WhatsApp number", Binding(get: { vm.number }, set: { vm.number = String($0.filter { $0.isNumber }.prefix(12)) }),
                      error: vm.errors["phone"], keyboard: .phonePad)
            }
            Field(inviteLocked ? "Email (from your invite)" : vm.p.email.hasSuffix("privaterelay.appleid.com") ? "Email (hidden by Apple)" : "Email",
                  .constant(vm.p.email), enabled: false)
            Dropdown(label: "UAE emirate", value: EMIRATES.first { $0.code == vm.p.emirate }?.name ?? "",
                     options: EMIRATES.map { $0.name }, error: vm.errors["emirate"]) { n in
                vm.p.emirate = EMIRATES.first { $0.name == n }?.code ?? vm.p.emirate
            }
            Field("Area (e.g. Deira, Al Nahda)", bind(\.area, 60), error: vm.errors["area"])
            Field("Company", bind(\.workplace, 80), error: vm.errors["workplace"])
            // 2.2.1: Company Location quick-pick (feeds car lift route matching)
            Dropdown(label: "Company Location", value: vm.p.companyLocation.ifBlank("Not set"), options: ["Not set"] + COMPANY_LOCATIONS) { c in vm.p.companyLocation = c == "Not set" ? "" : c }
        }
        NtCard {
            Text("Gender").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
            if edit {
                Note("Gender cannot be changed after joining. Contact FCB Dubai if it is wrong.")
                Text(vm.p.gender.capitalizedFirst).foregroundColor(.ink)
            } else {
                ChipRow(options: ["Female", "Male"], selected: vm.p.gender.isBlank ? nil : vm.p.gender.capitalizedFirst) { vm.p.gender = $0.lowercased() }
            }
            if let e = vm.errors["gender"] { Text(e).font(.system(size: 12)).foregroundColor(.urgentRed) }
            Note("Used only for access to the Ladies Only section.")
        }
        NtCard {
            SwitchRow(label: "Do you run a business?", checked: vm.p.hasBusiness) { vm.p.hasBusiness = $0 }
            if vm.p.hasBusiness {
                Field("Business name", bind(\.businessName, 80), error: vm.errors["businessName"])
                Dropdown(label: "Business type", value: vm.p.businessType, options: BUSINESS_TYPES, error: vm.errors["businessType"]) { vm.p.businessType = $0 }
                if vm.p.businessType == "Other" {
                    Field("Type of business", Binding(get: { vm.businessTypeOther }, set: { vm.businessTypeOther = String($0.prefix(40)) }))
                }
                Note("Members can find your business by its type. Only the business name, type, emirate and area are shown; contact is through the WhatsApp and Call buttons.")
            }
        }
        // 2.1.1: optional family details + spouse link
        FamilyDetailsCard(p: $vm.p, linkStatus: vm.p.spouseEmail.trimmed.lowercased() == (session.state.user?.spouseEmail ?? "") ? linkStatus : nil)
            .id("ntShot")
        // 2.9.5: optional Family Roots (visible only to matched relatives)
        NtCard {
            Text("Family Roots (optional)").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
            Field("Father's Name", bind(\.fatherName, 60))
            Field("Father's Tharavad Name", bind(\.fatherHouseName, 60))
            TharavadSuggestionsRow(typed: vm.p.fatherHouseName) { vm.p.fatherHouseName = String($0.prefix(60)) }
            Field("Mother's Name", bind(\.motherName, 60))
            Field("Mother's Tharavad Name", bind(\.motherHouseName, 60))
            TharavadSuggestionsRow(typed: vm.p.motherHouseName) { vm.p.motherHouseName = String($0.prefix(60)) }
            SwitchRow(label: "Keep my Family Roots hidden", checked: vm.p.hideFamilyRoots, sub: "When on, you will not appear in anyone else's relatives list") { vm.p.hideFamilyRoots = $0 }
            Note("Shown only to matched relatives — never in public lists.")
        }
        NtCard {
            Text("Optional, for smart alerts").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
            Dropdown(label: "Blood group", value: vm.p.bloodGroup.ifBlank("Not set"), options: ["Not set"] + BLOOD_GROUPS) { g in
                vm.p.bloodGroup = g == "Not set" ? "" : g
            }
            SwitchRow(label: "Blood Alert (willing to donate)", checked: vm.p.donor, sub: "High-priority alert when your blood group is needed") { vm.p.donor = $0; vm.p.alerts["blood"] = $0 }
            Text("Skills").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
            MultiChipRow(options: unique(SKILL_SUGGESTIONS + vm.p.skills), selected: vm.p.skills) { s in
                if vm.p.skills.contains(s) { vm.p.skills.removeAll { $0 == s } } else { vm.p.skills = Array((vm.p.skills + [s]).prefix(12)) }
            }
            HStack(alignment: .bottom, spacing: 8) {
                Field("Add another skill", Binding(get: { vm.customSkill }, set: { vm.customSkill = String($0.prefix(30)) }))
                Pill(text: "Add", filled: false) {
                    let s = vm.customSkill.trimmed
                    if !s.isBlank { vm.p.skills = Array(unique(vm.p.skills + [s]).prefix(12)); vm.customSkill = "" }
                }.padding(.bottom, 6)
            }
        }
        // 2.2.1: smart alerts (1-tap switches, no typing)
        NtCard {
            Text("Smart alerts").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
            SwitchRow(label: "Looking for Job", checked: vm.p.alert("job"), sub: "Jobs matching your profession and skills") { vm.p.alerts["job"] = $0 }
            SwitchRow(label: "Looking for Room / Flat", checked: vm.p.alert("room")) { vm.p.alerts["room"] = $0 }
            if vm.p.alert("room") {
                Dropdown(label: "Preferred emirate", value: EMIRATES.first { $0.code == vm.p.roomEmirate }?.name ?? "Same as my emirate",
                         options: ["Same as my emirate"] + EMIRATES.map { $0.name }) { n in vm.p.roomEmirate = EMIRATES.first { $0.name == n }?.code ?? "" }
            }
            SwitchRow(label: "Willing to Give Car Lift", checked: vm.p.alert("carGive"), sub: "Home area ↔ Company Location") { vm.p.alerts["carGive"] = $0 }
            SwitchRow(label: "Looking for Car Lift", checked: vm.p.alert("carLook"), sub: "Home area ↔ Company Location") { vm.p.alerts["carLook"] = $0 }
            SwitchRow(label: "Same-House Family Alerts", checked: vm.p.alert("house"), sub: "When someone from your house posts") { vm.p.alerts["house"] = $0 }
            SwitchRow(label: "Skill-match alerts", checked: vm.p.alert("skillMatch"), sub: "Help posts that need your skills") { vm.p.alerts["skillMatch"] = $0 }
            SwitchRow(label: "Gold & AED→INR rate alerts", checked: vm.p.alert("rates")) { vm.p.alerts["rates"] = $0 }
            SwitchRow(label: "UAE fuel price changes", checked: vm.p.alert("fuel")) { vm.p.alerts["fuel"] = $0 }
            SwitchRow(label: "Kozhikode flight deals", checked: vm.p.alert("flights")) { vm.p.alerts["flights"] = $0 }
            SwitchRow(label: "Thekkepuram news teasers", checked: vm.p.alert("news")) { vm.p.alerts["news"] = $0 }
            SwitchRow(label: "Eid & occasion wishes", checked: vm.p.alert("occasions")) { vm.p.alerts["occasions"] = $0 }
        }
        if let f = vm.failure { Text(f).font(.system(size: 13)).foregroundColor(.urgentRed) }
        PrimaryButton(edit ? "Save" : "Send to FCB Dubai for approval", busy: vm.busy) { vm.submit(edit: edit, onDone: onDone) }
        if !edit { SecondaryButton("Sign out") { auth.signOut() } }
    }

    var body: some View {
        Group {
            if edit {
                Screen("My profile", onBack: onDone) { form }
            } else {
                GateColumn {
                    BigLogo()
                    form
                    Spacer().frame(height: 24)
                }
            }
        }
        .onAppear { vm.load(edit: edit) }
        .task(id: (session.state.user?.spouseEmail ?? "") + "|" + (session.state.user?.linkedSpouseUid ?? "")) {
            #if SCREENSHOTS
            if !(session.state.user?.spouseEmail ?? "").isEmpty { linkStatus = .linked }
            return
            #endif
            if let u = session.state.user, !u.spouseEmail.isBlank { linkStatus = await Graph.family.status(u) } else { linkStatus = nil }
        }
    }
}

func unique(_ a: [String]) -> [String] {
    var seen = Set<String>(); return a.filter { seen.insert($0).inserted }
}

// =====================================================================================
// Waiting for FCB Dubai approval
// =====================================================================================
struct WaitingScreen: View {
    let rejected: Bool
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var session: Session
    @State private var busy = false
    @State private var note: String? = nil

    var body: some View {
        let user = Graph.auth.currentUser
        GateColumn {
            Spacer().frame(height: 48)
            BigLogo()
            NtCard {
                if rejected {
                    Heading("Membership request not approved")
                    Text("Thank you for your interest. The FCB Dubai admins could not approve this request. " +
                         "If you think this is a mistake, please contact a committee member.").foregroundColor(.ink)
                } else {
                    Heading(S.waitingTitle)
                    Text(S.waitingBody).foregroundColor(.ink)
                    Note("This screen updates by itself when you are approved.")
                }
                if let u = user, !u.isEmailVerified, !u.isGoogle, !u.isApple {
                    Divider().background(Color.line)
                    Note("Please also verify your email: open the link we sent to \(u.email ?? "").")
                    Button("Send the verification email again") {
                        launch {
                            if case .ok = await auth.sendVerification() { note = "Verification email sent." }
                            else { note = "Could not send the email right now." }
                        }
                    }.font(.system(size: 13, weight: .semibold)).foregroundColor(.violet)
                }
                if let n = note { Note(n) }
            }
            PrimaryButton("Refresh", busy: busy) {
                busy = true
                launch { await session.refresh(); busy = false }
            }
            SecondaryButton("Sign out") { auth.signOut() }
        }
        .task { if !rejected { Push.registerForPending() } }
    }
}
