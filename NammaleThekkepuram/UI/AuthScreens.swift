import SwiftUI
import MapKit
import AuthenticationServices

// Port of ui/AuthScreens.kt: Welcome / sign-in, mandatory onboarding (also "My profile"), waiting for approval.

private struct GateColumn<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: fit(14)) { content() }.padding(fit(20))
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.lavender.ignoresSafeArea())
    }
}

private struct BigLogo: View {
    var body: some View {
        VStack(spacing: fit(4)) {
            Image("LogoFull").resizable().scaledToFit().frame(width: fit(230))
                .clipShape(RoundedRectangle(cornerRadius: Corner.card)).accessibilityLabel(S.appName)
            Text(S.initiatedBy).font(.nt(size: 13)).foregroundColor(.muted)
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
            // golden section: 38 % of the free space above, 62 % below
            Spacer().frame(height: fit(max(36, (Fit320.height - 600) * Fit320.minor)))
            BigLogo()
            GradientCard {
                VStack(spacing: fit(4)) {
                    Text("Assalamu Alaikum").font(.nt(size: 24, weight: .bold)).foregroundColor(.white)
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
                .frame(maxWidth: .infinity, minHeight: fit(50), maxHeight: fit(50))
                .clipShape(Capsule())
                .disabled(busy)
                if let m = message {
                    Text(m).font(.nt(size: 13)).foregroundColor(.urgentRed)
                }
                Text("New members are approved by FCB Dubai admins").font(.nt(size: 13)).foregroundColor(.muted)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
            Button("Privacy policy") { Outbound.openUrl(Links.privacy) }.font(.nt(size: 13)).foregroundColor(.accentText).padding(fit(8))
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
    @Published var customProfession = ""   // 3.0.2: "Add another profession" box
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

    private func validate(edit: Bool) -> (UserProfile, [String: String]) {
        var e: [String: String] = [:]
        let phone = Phone.normalise(number, defaultCode: code)
        if !(2...60).contains(p.fullName.trimmed.count) { e["fullName"] = "Enter your full name (2 to 60 characters)" }
        if p.houseName.isBlank { e["houseName"] = "Enter your Tharavad Name" }
        if p.profession.isBlank { e["profession"] = "Enter your profession" }
        if number.isBlank || !Phone.isValid(phone) { e["phone"] = "Enter a valid WhatsApp number" }
        // 2.9.5: sign-up and Profile edit both need a UAE mobile (admins exempt)
        else if !Graph.isAdmin && !PhoneRules295.isUaeMobile(number, code: code) { e["phone"] = PhoneRules295.uaeOnlyMessage }
        if !EMIRATES.contains(where: { $0.code == p.emirate }) { e["emirate"] = "Choose your emirate" }
        if p.gender != "female" && p.gender != "male" { e["gender"] = "Choose one" }
        if !edit && p.maritalStatus.isBlank { e["maritalStatus"] = "Choose your marital status" }
        if !edit && p.bloodGroup.isBlank { e["bloodGroup"] = "Choose your blood group" }
        if !edit && p.skills.isEmpty { e["skills"] = "Select at least one skill" }
        let personal = p.contactEmail.trimmed
        let hiddenEmail = p.email.trimmed.isEmpty || p.email.lowercased().hasSuffix("privaterelay.appleid.com")
        if hiddenEmail && !personal.isEmpty && !Outbound.isEmail(personal) { e["contactEmail"] = "Enter a valid email, or leave it empty" }
        let type = p.businessType == "Other" ? businessTypeOther.trimmed : p.businessType
        var out = p
        if let parsed = GoogleMapsLinkParser.parseCoords(out.businessMapUrl) {
            out.businessLat = parsed.0
            out.businessLng = parsed.1
        }
        if out.hasBusiness {
            if out.businessName.isBlank { e["businessName"] = "Enter the business name" }
            if type.isBlank { e["businessType"] = "Choose the business category" }
            let hasLoc = !out.businessMapUrl.isBlank || (out.businessLat != nil && out.businessLng != nil)
            if !hasLoc { e["businessLocation"] = "Add your Google Maps link, drop a pin, or use your current location" }
            if out.businessEmirate.isBlank { out.businessEmirate = out.emirate }
        }
        out.phone = phone; out.businessType = type
        return (out, e)
    }

    /// 3.0.2: a profession typed in "Add another profession" but not yet added is applied on Save / Continue.
    func applyPendingProfession() {
        let typed = customProfession.trimmed
        if !typed.isBlank { p.profession = typed; customProfession = "" }
    }

    /// 3.0.2: a skill typed in "Add another skill" but not yet added is applied on Save / Continue.
    func applyPendingSkill() {
        let s = customSkill.trimmed
        if !s.isBlank && !p.skills.contains(where: { $0.lowercased() == s.lowercased() }) {
            p.skills = Array((p.skills + [s]).prefix(12))
        }
        customSkill = ""
    }

    func submit(edit: Bool, onDone: @escaping () -> Void) {
        applyPendingProfession()
        applyPendingSkill()
        let (profile, errs) = validate(edit: edit)
        if !errs.isEmpty { errors = errs; failure = "Please fill in the marked fields."; return }
        errors = [:]; busy = true; failure = nil
        launch {
            do {
                if edit { try await Graph.users.updateProfile(profile) } else { try await Graph.users.submitOnboarding(profile) }
                _ = await SpouseAutoLink303.apply(spouseName: profile.spouseName, spouseHouse: profile.spouseHouseName, force: true)   // 3.0.3
                Task { await Tharavads.saveNewIfMissing([profile.houseName, profile.fatherHouseName, profile.motherHouseName, profile.spouseHouseName]) }
                Task { await ProfileLists302.saveNewIfMissing(profession: profile.profession, skills: profile.skills) }   // 3.0.2 shared lists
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
    @State private var showChangeReq = false
    @State private var reqName = ""
    @State private var reqTharavad = ""
    @State private var reqReason = ""
    @State private var reqBusy = false
    let edit: Bool
    let onDone: () -> Void
    @EnvironmentObject var auth: AuthManager
    @StateObject private var vm = OnboardingModel()
    // 2.1.1: spouse link status from the saved profile
    @EnvironmentObject var session: Session
    @State private var linkStatus: SpouseLink? = nil
    @State private var spouseRootsNote303 = ""   // 3.0.3
    @State private var showBizPinPicker = false
    @State private var locatingBiz = false
    @State private var openOptional: Set<String> = []
    // 3.0.2: member-added professions / skills shared by all members (config/profileLists, 1 cached read)
    @State private var sharedProfessions: [String] = ProfileLists302.professions
    @State private var sharedSkills: [String] = ProfileLists302.skills

    private let professionPicks = ["Engineer", "IT / Software", "Accounts / Finance", "Sales / Marketing", "Healthcare", "Business Owner", "Teacher", "Driver / Logistics"]
    private let interestPicks = ["Cricket", "Football", "Badminton", "Walking / Fitness", "Business Networking", "Volunteering", "Food & Cooking", "Travel"]

    private func bind(_ kp: WritableKeyPath<UserProfile, String>, _ max: Int) -> Binding<String> {
        Binding(get: { vm.p[keyPath: kp] }, set: { vm.p[keyPath: kp] = String($0.prefix(max)) })
    }

    /// 3.0.2: set the typed profession as the member's profession so it appears selected in the grid.
    private func addCustomProfession() {
        let typed = vm.customProfession.trimmed
        guard !typed.isBlank else { return }
        vm.p.profession = professionPicks.first(where: { $0.lowercased() == typed.lowercased() }) ?? typed
        vm.customProfession = ""
        vm.errors["profession"] = nil
    }

    @ViewBuilder private var form: some View {
        let inviteLocked = !edit && !Graph.local.pendingInviteEmail.isBlank
        if edit { ProfileCompletionCard(pct: vm.p.profilePercent) }
        if !edit {
            GradientCard {
                Text("Tell us about you").font(.nt(size: 20, weight: .bold)).foregroundColor(.white)
                Text("FCB Dubai admins use these details to approve your membership. Only you and the admins can see them.")
                    .font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
            }
        }

        // ---------- 1. Required details (10 items) ----------
        NtCard {
            Text("Required details").font(.nt(size: 16, weight: .bold)).foregroundColor(.brandText)
            Field(edit ? "Full name (locked)" : "Full name *", bind(\.fullName, 60), error: vm.errors["fullName"], enabled: !edit)
            HStack(alignment: .top, spacing: fit(8)) {
                Dropdown(label: "Code", value: "+971", options: ["+971"]) { _ in }.frame(width: fit(96))
                Field("Mobile / WhatsApp *", Binding(get: { vm.number }, set: { vm.number = String($0.filter { $0.isNumber }.prefix(12)) }),
                      error: vm.errors["phone"], keyboard: .phonePad)
            }
            Field(inviteLocked ? "Email (from your invite)" : vm.p.email.hasSuffix("privaterelay.appleid.com") ? "Email (hidden by Apple)" : "Email",
                  .constant(vm.p.email), enabled: false)
            if vm.p.email.trimmed.isEmpty || vm.p.email.lowercased().hasSuffix("privaterelay.appleid.com") {
                Field("Personal email (optional, for community updates)", Binding(
                    get: { vm.p.contactEmail },
                    set: { vm.p.contactEmail = String($0.prefix(120)) }
                ), error: vm.errors["contactEmail"], keyboard: .emailAddress)
            }
            Field(edit ? "Tharavad Name (locked)" : "Tharavad Name *", bind(\.houseName, 60), error: vm.errors["houseName"], enabled: !edit)
            if !edit {
                HouseMatcher(typed: vm.p.houseName) { vm.p.houseName = String($0.prefix(60)) }
            } else {
                HStack {
                    Text("Name & Tharavadu are locked after registration.").font(.nt(size: 12)).foregroundColor(.muted)
                    Spacer()
                    Pill(text: "Request change", filled: false, compact: true) {
                        reqName = vm.p.fullName
                        reqTharavad = vm.p.houseName
                        reqReason = ""
                        showChangeReq = true
                    }
                }
                .sheet(isPresented: $showChangeReq) {
                    NavigationView {
                        ScrollView(showsIndicators: false) {
                            VStack(alignment: .leading, spacing: fit(12)) {
                                Field("Requested Full Name", Binding(get: { reqName }, set: { reqName = String($0.prefix(60)) }))
                                Field("Requested Tharavadu", Binding(get: { reqTharavad }, set: { reqTharavad = String($0.prefix(60)) }))
                                Field("Reason (optional)", Binding(get: { reqReason }, set: { reqReason = String($0.prefix(240)) }))
                                Note("An admin will review and apply your change.")
                                PrimaryButton("Submit request", busy: reqBusy) {
                                    launch {
                                        reqBusy = true
                                        do {
                                            try await ProfileChangeRepo302.submit(
                                                currentName: vm.p.fullName,
                                                currentTharavad: vm.p.houseName,
                                                requestedName: reqName,
                                                requestedTharavad: reqTharavad,
                                                reason: reqReason
                                            )
                                            Toast.show("Change request sent to admins")
                                            showChangeReq = false
                                        } catch { Toast.show("Could not submit request right now.") }
                                        reqBusy = false
                                    }
                                }
                            }.padding(fit(16))
                        }
                        .navigationTitle("Request change")
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showChangeReq = false } } }
                    }
                }
            }
        }

        // Gender & Marital Status (compact rectangular cards)
        NtCard {
            Text("Gender *").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            if edit {
                Note("Gender cannot be changed after joining. Contact FCB Dubai if it is wrong.")
                Text(vm.p.gender.capitalizedFirst).font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink)
            } else {
                RectOptionGrid(options: ["Female", "Male"], selected: vm.p.gender.isBlank ? nil : vm.p.gender.capitalizedFirst, columns: 2) {
                    vm.p.gender = $0.lowercased()
                }
            }
            if let e = vm.errors["gender"] { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }

            Divider().padding(.vertical, 2)
            Text("Marital status *").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            RectOptionGrid(options: ["Single", "Married"], selected: vm.p.maritalStatus.isBlank ? nil : vm.p.maritalStatus, columns: 2) {
                vm.p.maritalStatus = $0
            }
            if let e = vm.errors["maritalStatus"] { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
        }

        // UAE Emirate & Area (compact rectangular cards)
        NtCard {
            Text("UAE Emirate *").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            RectOptionGrid(options: EMIRATES.map { $0.name }, selected: emirateName(vm.p.emirate), columns: 2) { name in
                if let em = EMIRATES.first(where: { $0.name == name }) { vm.p.emirate = em.code }
            }
            if let e = vm.errors["emirate"] { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
            Field("Area / Neighbourhood (optional)", bind(\.area, 60))
            Field("Workplace / Company (optional)", bind(\.workplace, 80))
            Dropdown(label: "Company Location", value: vm.p.companyLocation.ifBlank("Not set"), options: ["Not set"] + COMPANY_LOCATIONS) { c in vm.p.companyLocation = c == "Not set" ? "" : c }
        }

        // Blood Group (compact rectangular cards)
        NtCard {
            Text("Blood group *").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            RectOptionGrid(options: BLOOD_GROUPS, selected: vm.p.bloodGroup.isBlank ? nil : vm.p.bloodGroup, columns: 4) { g in
                vm.p.bloodGroup = g
            }
            if let e = vm.errors["bloodGroup"] { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
        }

        // Profession & Skills (compact rectangular cards)
        NtCard {
            Text("Profession *").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            // 3.0.2: a custom profession shows as a selected option in the grid, and "Add another profession" + Add matches Skills.
            let currentProfession = vm.p.profession.trimmed
            let allProfessionPicks = ProfileLists302.merge(professionPicks, sharedProfessions)
            let professionOptions = (currentProfession.isBlank || allProfessionPicks.contains(where: { $0.lowercased() == currentProfession.lowercased() })) ? allProfessionPicks : allProfessionPicks + [currentProfession]
            RectOptionGrid(options: professionOptions, selected: currentProfession.isBlank ? nil : (professionOptions.first(where: { $0.lowercased() == currentProfession.lowercased() }) ?? currentProfession), columns: 2) {
                vm.p.profession = $0
                vm.customProfession = ""
                vm.errors["profession"] = nil
            }
            HStack(alignment: .bottom, spacing: fit(8)) {
                Field("Add another profession", Binding(get: { vm.customProfession }, set: { vm.customProfession = String($0.prefix(60)) }))
                    .submitLabel(.done)
                    .onSubmit { addCustomProfession() }
                Pill(text: "Add", filled: false) { addCustomProfession() }
            }
            if let e = vm.errors["profession"] { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }

            Divider().padding(.vertical, 2)
            Text("Skills *").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            MultiRectOptionGrid(options: ProfileLists302.merge(SKILL_SUGGESTIONS, sharedSkills, vm.p.skills), selected: vm.p.skills, columns: 2) { s in
                if vm.p.skills.contains(s) { vm.p.skills.removeAll { $0 == s } } else { vm.p.skills = Array((vm.p.skills + [s]).prefix(12)) }
            }
            if let e = vm.errors["skills"] { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
            HStack(alignment: .bottom, spacing: fit(8)) {
                Field("Add another skill", Binding(get: { vm.customSkill }, set: { vm.customSkill = String($0.prefix(40)) }))
                Pill(text: "Add", filled: false) {
                    let s = vm.customSkill.trimmed
                    if !s.isBlank && !vm.p.skills.contains(s) { vm.p.skills = Array((vm.p.skills + [s]).prefix(12)); vm.customSkill = "" }
                }
            }
        }

        // Business ("I own a business in UAE" — defaults to OFF; when ON, name, category, emirate, and exact Google Maps location are required)
        NtCard {
            SwitchRow(label: "I own a business in UAE", checked: vm.p.hasBusiness, sub: "List your business on Our Businesses & Live Map") { on in
                vm.p.hasBusiness = on
                if on && vm.p.businessEmirate.isBlank { vm.p.businessEmirate = vm.p.emirate }
            }
            if vm.p.hasBusiness {
                Field("Business name *", bind(\.businessName, 80), error: vm.errors["businessName"])
                Text("Business category *").font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink)
                RectOptionGrid(options: BUSINESS_TYPES, selected: vm.p.businessType.isBlank ? nil : vm.p.businessType, columns: 2) {
                    vm.p.businessType = $0
                }
                if let e = vm.errors["businessType"] { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
                if vm.p.businessType == "Other" {
                    Field("Type of business", Binding(get: { vm.businessTypeOther }, set: { vm.businessTypeOther = String($0.prefix(40)) }))
                }

                Text("Business Emirate *").font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink)
                RectOptionGrid(options: EMIRATES.map { $0.name }, selected: emirateName(vm.p.businessEmirate.ifBlank(vm.p.emirate)), columns: 2) { name in
                    if let em = EMIRATES.first(where: { $0.name == name }) { vm.p.businessEmirate = em.code }
                }

                Text("Exact business location (Google Maps) *").font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink)
                Field("Paste Google Maps link", Binding(get: { vm.p.businessMapUrl }, set: { val in
                    vm.p.businessMapUrl = String(val.prefix(300))
                    if let c = GoogleMapsLinkParser.parseCoords(val) {
                        vm.p.businessLat = c.0; vm.p.businessLng = c.1
                    }
                }), error: vm.errors["businessLocation"])
                HStack(spacing: fit(8)) {
                    Pill(text: locatingBiz ? "Locating…" : "Use my location", icon: "location.fill", filled: false, enabled: !locatingBiz, expand: true) {
                        locatingBiz = true
                        Task {
                            _ = await Loc.shared.refresh()
                            await MainActor.run {
                                locatingBiz = false
                                if let cur = Loc.autoPlace() {
                                    vm.p.businessLat = cur.lat; vm.p.businessLng = cur.lng
                                    vm.p.businessMapUrl = String(format: "https://maps.google.com/?q=%.6f,%.6f", cur.lat, cur.lng)
                                    Toast.show("Business pin set to your current location.")
                                } else {
                                    Toast.show("Allow location access or drop a pin on the map.")
                                }
                            }
                        }
                    }
                    Pill(text: "Drop map pin", icon: "mappin.and.ellipse", filled: true, expand: true) {
                        showBizPinPicker = true
                    }
                }
                if let lat = vm.p.businessLat, let lng = vm.p.businessLng {
                    Text(String(format: "✓ Exact map pin saved (%.4f, %.4f)", lat, lng))
                        .font(.nt(size: 12, weight: .semibold)).foregroundColor(Color(argb: 0xFF15803D))
                }
                Note("Your business will appear at this exact spot on the Our Businesses Live Map.")
                // 3.0.3: Optional Exclusive Member Offer toggle on Business Directory listing
                BusinessOfferToggle303(profile: vm.p)
            }
        }

        // ---------- 2. Optional one-tap sections ----------
        NtCard {
            Text("Optional details").font(.nt(size: 16, weight: .bold)).foregroundColor(.brandText)
            Note("Quick one-tap options you can fill in now or anytime later.")

            // Emergency Contact (shown on Emergency side of Member Card + Admins only)
            Text("Emergency Contact (private)").font(.nt(size: 14.5, weight: .semibold)).foregroundColor(.ink)
            Field("Contact name (e.g. Spouse, Brother)", bind(\.emergencyContactName, 60))
            HStack(spacing: fit(8)) {
                Field("Relation", bind(\.emergencyContactRelation, 30))
                Field("Phone number", bind(\.emergencyContactPhone, 24), keyboard: .phonePad)
            }
            Note("Shown on the Emergency side of your Member Card and to FCB Dubai admins only.")

            Divider().padding(.vertical, 2)
            SwitchRow(label: "Blood donor", checked: vm.p.donor, sub: "Receive high-priority alerts when your blood group is needed") {
                vm.p.donor = $0; vm.p.alerts["blood"] = $0
            }
            SwitchRow(label: "Emergency help volunteer", checked: vm.p.emergencyHelp, sub: "Available to help community members in urgent situations") {
                vm.p.emergencyHelp = $0
            }
            SwitchRow(label: "Carpool / Ride sharing", checked: vm.p.carpool, sub: "Open to sharing daily commute rides") {
                vm.p.carpool = $0; vm.p.alerts["carGive"] = $0
            }

            Divider().padding(.vertical, 2)
            Field("Native area in Thekkepuram / Kozhikode (optional)", bind(\.nativeArea, 60))

            Text("Interests (optional)").font(.nt(size: 14.5, weight: .semibold)).foregroundColor(.ink)
            MultiRectOptionGrid(options: interestPicks, selected: vm.p.interests, columns: 2) { item in
                if vm.p.interests.contains(item) { vm.p.interests.removeAll { $0 == item } } else { vm.p.interests.append(item) }
            }
        }

        // Kids & Family details
        FamilyDetailsCard(p: $vm.p, linkStatus: vm.p.spouseEmail.trimmed.lowercased() == (session.state.user?.spouseEmail ?? "") ? linkStatus : nil)
            .id("ntShot")

        // Family Roots (optional)
        NtCard {
            Text("Family Roots (optional)").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            Field("Father's Name", bind(\.fatherName, 60))
            Field("Father's Tharavad Name", bind(\.fatherHouseName, 60))
            TharavadSuggestionsRow(typed: vm.p.fatherHouseName) { vm.p.fatherHouseName = String($0.prefix(60)) }
            Field("Mother's Name", bind(\.motherName, 60))
            Field("Mother's Tharavad Name", bind(\.motherHouseName, 60))
            TharavadSuggestionsRow(typed: vm.p.motherHouseName) { vm.p.motherHouseName = String($0.prefix(60)) }
            // 3.0.3: Spouse's Name + Spouse's Tharavad Name; saving links the spouse automatically if they are on the app
            Field("Spouse's Name", bind(\.spouseName, 60))
            Field("Spouse's Tharavad Name", bind(\.spouseHouseName, 60))
            TharavadSuggestionsRow(typed: vm.p.spouseHouseName) { vm.p.spouseHouseName = String($0.prefix(60)) }
            if !spouseRootsNote303.isEmpty { Note(spouseRootsNote303) }
            SwitchRow(label: "Keep my Family Roots hidden", checked: vm.p.hideFamilyRoots, sub: "When on, you will not appear in anyone else's relatives list") { vm.p.hideFamilyRoots = $0 }
            Note("Shown only to matched relatives — never in public lists.")
        }

        // Smart Alerts (optional)
        NtCard {
            Text("Smart alerts (optional)").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            SwitchRow(label: "Room & Bedspace alerts", checked: vm.p.alert("rooms")) { vm.p.alerts["rooms"] = $0 }
            if vm.p.alert("rooms") {
                Dropdown(label: "Room emirate", value: vm.p.roomEmirate.isBlank ? "Same as my emirate" : emirateName(vm.p.roomEmirate),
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
        if let f = vm.failure { Text(f).font(.nt(size: 13)).foregroundColor(.urgentRed) }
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
                    Spacer().frame(height: fit(24))
                }
            }
        }
        .onAppear { vm.load(edit: edit) }
        .task {
            let lists = await ProfileLists302.load()
            sharedProfessions = lists.professions
            sharedSkills = lists.skills
        }
        .sheet(isPresented: $showBizPinPicker) {
            BusinessMapPinSheet300(
                initialLat: vm.p.businessLat ?? 25.2520,
                initialLng: vm.p.businessLng ?? 55.3100
            ) { lat, lng in
                vm.p.businessLat = lat
                vm.p.businessLng = lng
                vm.p.businessMapUrl = String(format: "https://maps.google.com/?q=%.6f,%.6f", lat, lng)
                showBizPinPicker = false
                Toast.show("Business map pin saved.")
            }
        }
        .task(id: (session.state.user?.spouseEmail ?? "") + "|" + (session.state.user?.linkedSpouseUid ?? "")) {
            #if SCREENSHOTS
            if !(session.state.user?.spouseEmail ?? "").isEmpty { linkStatus = .linked }
            return
            #endif
            if let u = session.state.user, !u.spouseEmail.isBlank { linkStatus = await Graph.family.status(u) } else { linkStatus = nil }
        }
        .task {
            // 3.0.3: spouse roots (private settings) + quiet re-check so a spouse who joined later gets linked
            guard edit else { return }
            let saved = await SpouseRootsStore303.load()
            if !saved.spouseName.isEmpty || !saved.spouseHouseName.isEmpty {
                vm.p.spouseName = saved.spouseName
                vm.p.spouseHouseName = saved.spouseHouseName
                spouseRootsNote303 = await SpouseAutoLink303.apply(spouseName: saved.spouseName, spouseHouse: saved.spouseHouseName, force: false)
            }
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
            Spacer().frame(height: fit(48))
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
                    Note("Please also verify your email: open the link we sent to \(u.email ?? "").")
                    Button("Send the verification email again") {
                        launch {
                            if case .ok = await auth.sendVerification() { note = "Verification email sent." }
                            else { note = "Could not send the email right now." }
                        }
                    }.font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText)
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


/// 3.0.0: Simple iOS 16-compatible map pin dropper for exact business location during registration/profile edit.
private struct BusinessMapPinSheet300: View {
    let onPick: (Double, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var region: MKCoordinateRegion

    init(initialLat: Double, initialLng: Double, onPick: @escaping (Double, Double) -> Void) {
        self.onPick = onPick
        _region = State(initialValue: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: initialLat, longitude: initialLng),
            span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
        ))
    }

    var body: some View {
        NavigationView {
            VStack(spacing: fit(12)) {
                Note("Drag and zoom the map so the purple pin sits right on your business location.")
                    .padding(.horizontal, fit(16))
                ZStack {
                    Map(coordinateRegion: $region)
                        .clipShape(RoundedRectangle(cornerRadius: Corner.card))
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: fit(36)))
                        .foregroundColor(.brandText)
                        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                        .offset(y: -16)
                }
                .padding(.horizontal, fit(16))
                Text(String(format: "Selected: %.5f, %.5f", region.center.latitude, region.center.longitude))
                    .font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.muted)
                PrimaryButton("Use this exact location") {
                    onPick(region.center.latitude, region.center.longitude)
                }
                .padding(.horizontal, fit(16)).padding(.bottom, fit(16))
            }
            .navigationTitle("Business location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }.foregroundColor(.brandText)
                }
            }
        }
    }
}


private struct BusinessOfferToggle303: View {
    let profile: UserProfile
    @State private var includeOffer = false
    @State private var offerTitle = ""
    @State private var offerDiscount = ""
    @State private var offerValid = ""
    @State private var busy = false

    var body: some View {
        Divider().padding(.vertical, fit(4))
        SwitchRow(label: "Include an Exclusive Member Offer", checked: includeOffer, sub: "Share a special discount under the Member Card (admin-approved)") {
            includeOffer = $0
        }
        if includeOffer {
            Field("Offer headline (e.g. 15% off for members)", $offerTitle)
            HStack(spacing: fit(8)) {
                Field("Discount badge", $offerDiscount)
                Field("Valid until", $offerValid)
            }
            Pill(text: busy ? "Sending offer…" : "Submit Offer for Approval", filled: false, expand: true) {
                guard !busy else { return }
                if profile.businessName.isBlank || offerTitle.isBlank {
                    Toast.show("Enter your business name and offer headline first.")
                    return
                }
                busy = true
                Task {
                    let cat = profile.businessType.isBlank ? "Home & Services" : profile.businessType
                    let (ok, msg) = await V303Api.submitOffer(
                        businessName: profile.businessName,
                        title: offerTitle,
                        discount: offerDiscount,
                        category: cat,
                        description: "",
                        validUntil: offerValid,
                        mapUrl: profile.businessMapUrl,
                        lat: profile.businessLat,
                        lng: profile.businessLng,
                        phone: profile.phone,
                        whatsapp: profile.phone,
                        emirate: emirateName(profile.businessEmirate.isBlank ? profile.emirate : profile.businessEmirate)
                    )
                    busy = false
                    Toast.show(msg)
                    if ok { offerTitle = ""; offerDiscount = ""; offerValid = ""; includeOffer = false }
                }
            }
        }
    }
}
