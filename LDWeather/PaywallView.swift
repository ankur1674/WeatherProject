import SwiftUI
import StoreKit

// MARK: - Paywall

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var premium = PremiumManager.shared
    @State private var selectedID    = PremiumManager.annualID
    @State private var appeared      = false
    // Whether this user can still use the intro trial (one per subscription group,
    // ever). Defaults false so we never advertise a trial a returning user won't get.
    @State private var trialEligible = false
    @State private var showPrivacyPolicy = false

    private var selectedProduct: Product? {
        premium.products.first { $0.id == selectedID } ?? premium.products.first
    }

    // Free-trial info read straight from StoreKit, so it's correct whether the offer
    // comes from the local config or App Store Connect (and hidden if there's none).
    private func trialPeriod(for product: Product?) -> (value: Int, unit: String)? {
        guard trialEligible,
              let offer = product?.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        let base: String
        switch offer.period.unit {
        case .day:   base = "day"
        case .week:  base = "week"
        case .month: base = "month"
        case .year:  base = "year"
        @unknown default: base = "day"
        }
        return (offer.period.value, base)
    }

    // "Start 3-Day Free Trial" when eligible, else "Start Premium"
    private var ctaTitle: String {
        guard let t = trialPeriod(for: selectedProduct) else { return "Start Premium" }
        return "Start \(t.value)-\(t.unit.capitalized) Free Trial"
    }

    // Intro offers are one-per-subscription-group per user, so any product in the
    // group answers eligibility for all of them.
    private func checkTrialEligibility() async {
        guard let sub = premium.products.first?.subscription else { return }
        trialEligible = await sub.isEligibleForIntroOffer
    }

    // "3 days free, then $35.99 / year"
    private func trialSubtitle(for product: Product) -> String? {
        guard let t = trialPeriod(for: product) else { return nil }
        let period = product.id == PremiumManager.annualID ? "year" : "month"
        let plural = t.value == 1 ? t.unit : "\(t.unit)s"
        return "\(t.value) \(plural) free, then \(product.displayPrice) / \(period)"
    }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    dismissHandle
                    headerSection.padding(.top, 8)
                    featuresSection.padding(.top, 28)
                    plansSection.padding(.top, 20)
                    ctaButton.padding(.top, 22)
                    legalSection.padding(.top, 14)
                    Spacer().frame(height: 36)
                }
                .padding(.horizontal, 24)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 20)
                .animation(.spring(response: 0.55, dampingFraction: 0.82), value: appeared)
            }
        }
        .onAppear {
            appeared = true
            if premium.products.isEmpty {
                Task { await premium.loadProducts() }
            }
        }
        .task {
            await premium.refreshPremiumStatus()
            await checkTrialEligibility()
        }
        .onChange(of: premium.products.count) { _ in
            Task { await checkTrialEligibility() }
        }
        .onChange(of: premium.isPremium) { unlocked in
            if unlocked { dismiss() }
        }
        .alert("Error", isPresented: Binding(
            get: { premium.purchaseError != nil },
            set: { if !$0 { premium.purchaseError = nil } }
        )) {
            Button("OK", role: .cancel) { premium.purchaseError = nil }
        } message: {
            Text(premium.purchaseError ?? "")
        }
    }

    // MARK: Background

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.03, blue: 0.18),
                    Color(red: 0.04, green: 0.07, blue: 0.22)
                ],
                startPoint: .top, endPoint: .bottom
            )
            // Soft aurora glow
            RadialGradient(
                colors: [Color(red: 0.50, green: 0.25, blue: 0.85).opacity(0.22), .clear],
                center: .init(x: 0.5, y: 0.15), startRadius: 0, endRadius: 280
            )
        }
    }

    // MARK: Dismiss handle

    private var dismissHandle: some View {
        HStack {
            Spacer()
            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.64))
                    .padding(9)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
        }
        .padding(.top, 14)
    }

    // MARK: Header

    private var headerSection: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [premiumPurple.opacity(0.35), .clear],
                        center: .center, startRadius: 0, endRadius: 55))
                    .frame(width: 110, height: 110)
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 76, height: 76)
                    .overlay(
                        Circle().stroke(
                            LinearGradient(
                                colors: [premiumPurple, premiumBlue],
                                startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1.5)
                    )
                Image(systemName: "sparkles")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(LinearGradient(
                        colors: [premiumPurple, premiumBlue],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
            }

            VStack(spacing: 7) {
                Text("OURSKY PREMIUM")
                    .brandStyle(22)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.white)
                Text("Connect closer, whatever the weather.")
                    .font(.system(size: 15, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.67))
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: Features

    private var featuresSection: some View {
        VStack(spacing: 14) {
            // Partner Sync is only advertised when the feature is enabled in the app.
            if FeatureFlags.partnerLocationSharing {
                featureRow(
                    icon: "link.circle.fill",
                    color: Color(red: 0.45, green: 0.78, blue: 1.0),
                    title: "Location Sync",
                    subtitle: "Real-time location sharing with your person"
                )
                Divider().background(Color.white.opacity(0.07))
            }
            featureRow(
                icon: "brain.head.profile",
                color: premiumPurple,
                title: "AI Vibe Check",
                subtitle: "Weather mood readings powered by AI"
            )
            Divider().background(Color.white.opacity(0.07))
            featureRow(
                icon: "cloud.bolt.rain.fill",
                color: Color(red: 1.0, green: 0.68, blue: 0.3),
                title: "Storm Radar",
                subtitle: "Live radar when storms approach either city"
            )
            Divider().background(Color.white.opacity(0.07))
            featureRow(
                icon: "exclamationmark.triangle.fill",
                color: Color(red: 1.0, green: 0.85, blue: 0.35),
                title: "Alerts in Their City",
                subtitle: "Instant push the moment severe weather hits their city"
            )
        }
        .padding(20)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private func featureRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color.opacity(0.14))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundColor(.white.opacity(0.64))
            }
            Spacer()
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(color.opacity(0.8))
        }
    }

    // MARK: Plans

    private var plansSection: some View {
        VStack(spacing: 10) {
            if premium.products.isEmpty {
                ProgressView().tint(.white.opacity(0.4))
                    .frame(maxWidth: .infinity).frame(height: 100)
            } else {
                ForEach(premium.products) { product in
                    planCard(for: product)
                }
            }
        }
    }

    private func planCard(for product: Product) -> some View {
        let isSelected = product.id == selectedID
        let isAnnual   = product.id == PremiumManager.annualID

        return Button { selectedID = product.id } label: {
            HStack(spacing: 14) {
                // Radio circle
                ZStack {
                    Circle()
                        .stroke(
                            isSelected
                                ? AnyShapeStyle(LinearGradient(colors: [premiumPurple, premiumBlue], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(Color.white.opacity(0.18)),
                            lineWidth: 2)
                        .frame(width: 22, height: 22)
                    if isSelected {
                        Circle()
                            .fill(LinearGradient(colors: [premiumPurple, premiumBlue], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 11, height: 11)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(isAnnual ? "Annual" : "Monthly")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("\(product.displayPrice)\(isAnnual ? " / year" : " / month")")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundColor(.white.opacity(0.67))
                    if let trial = trialPeriod(for: product) {
                        Text("\(trial.value)-\(trial.unit) free trial")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(premiumBlue)
                    }
                }

                Spacer()

                if isAnnual {
                    Text("BEST VALUE")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(0.5)
                        .foregroundColor(.white)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(
                            LinearGradient(colors: [premiumPurple, premiumBlue],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? premiumPurple.opacity(0.16) : Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        isSelected
                            ? AnyShapeStyle(LinearGradient(colors: [premiumPurple.opacity(0.7), premiumBlue.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(Color.white.opacity(0.07)),
                        lineWidth: 1.5)
            )
            .animation(.easeInOut(duration: 0.15), value: isSelected)
        }
        .buttonStyle(.plain)
    }

    // MARK: CTA

    private var ctaButton: some View {
        Button {
            guard let product = selectedProduct else { return }
            Task { await premium.purchase(product) }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(
                        colors: [premiumPurple, premiumBlue],
                        startPoint: .leading, endPoint: .trailing))
                if premium.isPurchasing {
                    ProgressView().tint(.white)
                } else {
                    Text(ctaTitle)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 58)
            .shadow(color: premiumPurple.opacity(0.45), radius: 16, y: 6)
        }
        .disabled(premium.isPurchasing || selectedProduct == nil)
    }

    // MARK: Legal

    private var legalSection: some View {
        VStack(spacing: 10) {
            Button {
                Task { await premium.restorePurchases() }
            } label: {
                Text("Restore Purchases")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundColor(.white.opacity(0.61))
                    .underline()
            }
            Text(legalCopy)
                .font(.system(size: 11, design: .rounded))
                .foregroundColor(.white.opacity(0.52))
                .multilineTextAlignment(.center)
            // Required by App Review (3.1.2) for auto-renewable subscriptions.
            HStack(spacing: 16) {
                Link("Terms of Use",
                     destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                Button("Privacy Policy") { showPrivacyPolicy = true }
            }
            .font(.system(size: 11, design: .rounded))
            .foregroundColor(.white.opacity(0.61))
        }
        .sheet(isPresented: $showPrivacyPolicy) { PrivacyPolicyView() }
    }

    // Legal copy adapts to whether the selected plan starts with a free trial.
    private var legalCopy: String {
        if let p = selectedProduct, let s = trialSubtitle(for: p) {
            return "\(s). Renews automatically until cancelled. Cancel anytime in Settings → Apple ID."
        }
        return "Subscription renews automatically. Cancel anytime in Settings → Apple ID."
    }

    // MARK: Colors

    private let premiumPurple = Color(red: 0.65, green: 0.35, blue: 1.00)
    private let premiumBlue   = Color(red: 0.40, green: 0.65, blue: 1.00)
}

// MARK: - Locked Feature Card (used inline on dashboard)

struct LockedFeatureCard: View {
    let icon:      String
    let title:     String
    let subtitle:  String
    let accent:    Color
    let onUpgrade: () -> Void

    var body: some View {
        Button(action: onUpgrade) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.65, green: 0.35, blue: 1.0).opacity(0.14))
                        .frame(width: 46, height: 46)
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundColor(Color(red: 0.65, green: 0.35, blue: 1.0).opacity(0.7))
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color(red: 0.65, green: 0.35, blue: 1.0))
                        Text(title)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Text(subtitle)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundColor(.white.opacity(0.64))
                }

                Spacer()

                Text("Upgrade")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.65, green: 0.35, blue: 1.0),
                                     Color(red: 0.40, green: 0.65, blue: 1.0)],
                            startPoint: .leading, endPoint: .trailing)
                    )
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(red: 0.65, green: 0.35, blue: 1.0).opacity(0.25), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
