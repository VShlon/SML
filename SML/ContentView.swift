//
//  ContentView.swift
//  SML
//
//  Version: 1.0.1
//  Author: Nuvren.com
//
//  Назначение:
//  - SwiftUI TabView с кастомной логикой выбора вкладок.
//  - UIKit bridge для определения повторного нажатия на текущую вкладку.
//  - More открывается как sheet, а не как обычная вкладка.
//  - Ссылки из More могут открываться поверх основного окна приложения.
//  - Push routing направляет пользователя в нужную вкладку по роли.
//

import SwiftUI
import UIKit

enum Tab: Hashable {
    case left1
    case left2
    case center
    case right1
    case right2
}

extension Notification.Name {
    static let smlPresentMainWindowPage = Notification.Name("smlPresentMainWindowPage")
}

// MARK: - Routes (one truth for iPhone and iPad; Android RoleRoutes.kt mirrors it 1:1)

enum SMLRoutes {

    static let base = "https://stmaryslandscaping.ca"

    /// Tab that owns a site URL for the role. Anything not owned by a tab returns .left1.
    static func tab(for url: URL, mode: RoleState.Mode) -> Tab {
        let path = url.path.lowercased()
        func has(_ parts: String...) -> Bool { parts.contains { path.contains($0) } }
        switch mode {
        case .guest:
            if has("/account", "/login", "/register", "/lost-password", "/reset-password") { return .left2 }
            if has("/new-request") { return .center }
            if has("/services") { return .right1 }
        case .client:
            if has("/my-requests") { return .left2 }
            if has("/new-request") { return .center }
            if has("/account") { return .right1 }
        case .worker:
            if has("/account-workday") { return .left2 }
            if has("/tasks-today") { return .center }
            if has("/account-report") { return .right1 }
        case .accountant:
            if has("/monthly-billing") { return .left2 }
            if has("/account-workday") { return .center }
            if has("/payroll-review") { return .right1 }
        case .admin:
            if has("/create-task") { return .left2 }
            if has("/workspace") { return .center }
            if has("/all-tasks") { return .right1 }
        case .owner, .menager:
            if has("/tasks-today") { return .left2 }
            if has("/account-workday") { return .center }
            if has("/task-history") { return .right1 }
        }
        return .left1
    }

    /// Guests and clients have a native Home in the first tab: it cannot show a web page.
    static func hasNativeHome(_ mode: RoleState.Mode) -> Bool {
        mode == .guest || mode == .client
    }

    static func isHomePath(_ url: URL) -> Bool {
        let p = url.path
        return p.isEmpty || p == "/"
    }

    /// Title for a page opened over the app (a page no tab owns).
    static func pageTitle(for url: URL) -> String {
        let parts = url.path.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        guard let first = parts.first else { return "St. Marys Landscaping" }
        let known: [String: String] = [
            "projects": "Projects", "services": "Services", "materials": "Materials",
            "contact": "Contact", "order-history": "Order History", "account-addresses": "Addresses",
            "account-report": "Support", "account": "Account", "privacy-policy": "Privacy Policy",
            "terms-of-service": "Terms of Service", "account-details": "Account Details"
        ]
        if let t = known[first.lowercased()] { return t }
        return first.replacingOccurrences(of: "-", with: " ").capitalized
    }

    /// sml:// host -> site URL (widgets, shortcuts, Live Activity taps).
    static func url(forAppHost host: String) -> URL? {
        let map: [String: String] = [
            "tasks-today": "/tasks-today/", "tasks": "/tasks-today/", "workday": "/account-workday/",
            "home": "/", "requests": "/my-requests/", "quote": "/new-request/", "new-request": "/new-request/",
            "account": "/account/", "workspace": "/workspace/", "all-tasks": "/all-tasks/",
            "create": "/create-task/", "report": "/account-report/", "services": "/services/",
            "billing": "/monthly-billing/", "payroll": "/payroll-review/", "task-history": "/task-history/"
        ]
        guard let path = map[host.lowercased()] else { return nil }
        return URL(string: base + path)
    }
}

struct ContentView: View {

    @Environment(\.scenePhase) private var scenePhase

    @State private var selected: Tab = .left1
    @State private var lastNonMoreTab: Tab = .left1
    @State private var showMoreSheet: Bool = false
    @State private var mainWindowPage: MainWindowPage? = nil

    @StateObject private var push = PushState.shared
    @StateObject private var roleState = RoleState.shared

    @State private var left1Token = UUID()
    @State private var left2Token = UUID()
    @State private var centerToken = UUID()
    @State private var right1Token = UUID()

    @State private var left1Command: WebNavigationCommand? = nil
    @State private var left2Command: WebNavigationCommand? = nil
    @State private var centerCommand: WebNavigationCommand? = nil
    @State private var right1Command: WebNavigationCommand? = nil

    @State private var suppressReloadOnce: Bool = false
    @State private var needsHomeRefreshAfterExternal: Bool = false
    @State private var pendingSiriRoute: String? = nil
    @State private var pendingWidgetRoute: String? = nil
    @State private var pendingUniversalLink: URL? = nil

    private let allowedHost = "stmaryslandscaping.ca"

    private let brand = UIColor(red: 67 / 255.0, green: 130 / 255.0, blue: 57 / 255.0, alpha: 1.0)
    private let blackSelected = UIColor(red: 67 / 255.0, green: 130 / 255.0, blue: 57 / 255.0, alpha: 1.0)
    private let blackUnselected = UIColor(red: 67 / 255.0, green: 130 / 255.0, blue: 57 / 255.0, alpha: 0.35)

    var body: some View {
        // A tap on the tab that is already selected comes through this setter with the
        // same value: that is the reselect (back to the tab's page, or scroll to the top).
        TabView(selection: Binding(
            get: { selected },
            set: { newTab in
                if newTab == selected { handleTabReselect(newTab, mode: roleState.mode) }
                else { selected = newTab }
            }
        )) {

            ForEach(makeTabs(for: roleState.mode), id: \.tab) { spec in
                tabBody(spec)
                    .tag(spec.tab)
                    .tabItem { tabLabel(spec) }
            }

            Color.clear
                .tag(Tab.right2)
                .tabItem {
                    Label { Text("") } icon: { Image(systemName: "ellipsis") }
                        .labelStyle(.iconOnly)
                }
        }
        .sheet(isPresented: $showMoreSheet) {
            SMLMoreRootView()
                .preferredColorScheme(.light)
        }
        .fullScreenCover(item: $mainWindowPage) { page in
            MainWindowWebScreen(title: page.title, url: page.url)
                .preferredColorScheme(.light)
        }
        .onAppear {
            roleState.refresh()
            applyTabBarAppearance()
        }
        .onChange(of: roleState.mode) { oldMode, newMode in
            // Skip if mode hasn't actually changed — RoleState guards this too,
            // but belt-and-suspenders prevents tab resets during fast navigation.
            guard oldMode != newMode else { return }

            applyTabBarAppearance()

            if newMode == .guest {
                if #available(iOS 16.2, *) { SMLLiveActivityManager.shared.endAllForSignOut() }
                smlWidgetWrite(role: "guest")
            }

            // If a widget route was stored while the role was still loading, apply it now.
            if oldMode == .guest, newMode != .guest, let route = pendingWidgetRoute {
                pendingWidgetRoute = nil
                applyWidgetRoute(route, mode: newMode)
                return
            }

            // A Universal Link can arrive before the signed-in role has loaded.
            // Reapply the exact URL after the role is known so it opens in the
            // correct tab instead of being replaced by that tab's root page.
            if oldMode == .guest, newMode != .guest, let url = pendingUniversalLink {
                pendingUniversalLink = nil
                applyUniversalLink(url, mode: newMode)
                return
            }

            // If a Siri route was stored while the role was still unknown, apply it now.
            if oldMode == .guest, newMode != .guest, let route = pendingSiriRoute {
                pendingSiriRoute = nil
                selectProgrammatically(siriTab(for: route, mode: newMode))
                return
            }

            let fallback = tabForRoleTransition(from: oldMode, to: newMode, current: lastNonMoreTab)

            selectProgrammatically(fallback)
            resetAllTabsToRoot()
        }
        .onChange(of: selected) { _, newTab in

            if newTab == .right2 {
                showMoreSheet = true
                suppressReloadOnce = true
                selected = lastNonMoreTab
                return
            }

            lastNonMoreTab = newTab

            if suppressReloadOnce {
                suppressReloadOnce = false
                return
            }

            if shouldResetOnSelect(tab: newTab, mode: roleState.mode) {
                resetTabToRoot(newTab)
            }
        }
        .onOpenURL { url in
            routeFromIncomingURL(url, mode: roleState.mode)
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            guard let url = activity.webpageURL else { return }
            routeFromIncomingURL(url, mode: roleState.mode)
        }
        .onReceive(push.$openCommand) { cmd in
            guard let cmd else { return }
            routeFromPush(cmd, mode: roleState.mode)
            push.consumeOpenCommand(cmd)
        }
        .onReceive(NotificationCenter.default.publisher(for: .smlPresentMainWindowPage)) { note in
            guard
                let userInfo = note.userInfo,
                let title = userInfo["title"] as? String,
                let url = userInfo["url"] as? URL
            else {
                return
            }

            showMoreSheet = false
            mainWindowPage = MainWindowPage(title: title, url: url)
        }
        .onReceive(NotificationCenter.default.publisher(for: .smlSwitchTab)) { note in
            guard
                let rawValue = note.userInfo?["tab"] as? String,
                let tab = Tab(rawValue: rawValue)
            else { return }
            selectProgrammatically(tab)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                roleState.refresh()
                applyTabBarAppearance()

                if needsHomeRefreshAfterExternal {
                    needsHomeRefreshAfterExternal = false
                    selectProgrammatically(.left1)
                    resetAllTabsToRoot()
                }

                // Handle Siri shortcut routing (app was in background when Siri fired).
                // Must use the shared App Group store - intents write there from a separate process.
                if let route = UserDefaults.siriRouteStore.consumeSiriRoute() {
                    applySiriRoute(route)
                }
            }
        }
        // Handle Siri shortcut routing when the app is already active.
        .onReceive(NotificationCenter.default.publisher(for: .smlSiriRoute)) { _ in
            if let route = UserDefaults.siriRouteStore.consumeSiriRoute() {
                applySiriRoute(route)
            }
        }
        .preferredColorScheme(.light)
    }

    // MARK: - Политика сброса

    private func shouldResetOnSelect(tab: Tab, mode: RoleState.Mode) -> Bool {
        if tab == .center && (mode == .guest || mode == .client) {
            return false
        }
        return true
    }

    // MARK: - Модель вкладок

    private struct TabSpec {
        let tab: Tab
        let systemImage: String
        let isCenter: Bool
        let url: String
        let token: UUID
        let command: WebNavigationCommand?
    }

    private func makeTabs(for mode: RoleState.Mode) -> [TabSpec] {
        switch mode {

        case .guest:
            return [
                .init(
                    tab: .left1,
                    systemImage: "house",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/",
                    token: left1Token,
                    command: left1Command
                ),
                .init(
                    tab: .left2,
                    systemImage: "person",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/account/",
                    token: left2Token,
                    command: left2Command
                ),
                .init(
                    tab: .center,
                    systemImage: "paperplane",
                    isCenter: true,
                    url: "https://stmaryslandscaping.ca/new-request/",
                    token: centerToken,
                    command: centerCommand
                ),
                .init(
                    tab: .right1,
                    systemImage: "leaf",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/services/",
                    token: right1Token,
                    command: right1Command
                ),
            ]

        case .client:
            return [
                .init(
                    tab: .left1,
                    systemImage: "house",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/",
                    token: left1Token,
                    command: left1Command
                ),
                .init(
                    tab: .left2,
                    systemImage: "list.bullet.clipboard",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/my-requests/",
                    token: left2Token,
                    command: left2Command
                ),
                .init(
                    tab: .center,
                    systemImage: "paperplane",
                    isCenter: true,
                    url: "https://stmaryslandscaping.ca/new-request/",
                    token: centerToken,
                    command: centerCommand
                ),
                .init(
                    tab: .right1,
                    systemImage: "person.crop.circle",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/account/",
                    token: right1Token,
                    command: right1Command
                ),
            ]

        case .worker:
            return [
                .init(
                    tab: .left1,
                    systemImage: "house",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/",
                    token: left1Token,
                    command: left1Command
                ),
                .init(
                    tab: .left2,
                    systemImage: "calendar",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/account-workday/",
                    token: left2Token,
                    command: left2Command
                ),
                .init(
                    tab: .center,
                    systemImage: "checklist",
                    isCenter: true,
                    url: "https://stmaryslandscaping.ca/tasks-today/",
                    token: centerToken,
                    command: centerCommand
                ),
                .init(
                    tab: .right1,
                    systemImage: "exclamationmark.bubble",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/account-report/",
                    token: right1Token,
                    command: right1Command
                ),
            ]

        case .accountant:
            return [
                .init(
                    tab: .left1,
                    systemImage: "house",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/",
                    token: left1Token,
                    command: left1Command
                ),
                .init(
                    tab: .left2,
                    systemImage: "calendar.badge.clock",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/monthly-billing/",
                    token: left2Token,
                    command: left2Command
                ),
                .init(
                    tab: .center,
                    systemImage: "briefcase",
                    isCenter: true,
                    url: "https://stmaryslandscaping.ca/account-workday/",
                    token: centerToken,
                    command: centerCommand
                ),
                .init(
                    tab: .right1,
                    systemImage: "dollarsign.square",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/payroll-review/",
                    token: right1Token,
                    command: right1Command
                ),
            ]

        case .admin:
            return [
                .init(
                    tab: .left1,
                    systemImage: "house",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/",
                    token: left1Token,
                    command: left1Command
                ),
                .init(
                    tab: .left2,
                    systemImage: "plus.square",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/create-task/",
                    token: left2Token,
                    command: left2Command
                ),
                .init(
                    tab: .center,
                    systemImage: "rectangle.3.group",
                    isCenter: true,
                    url: "https://stmaryslandscaping.ca/workspace/",
                    token: centerToken,
                    command: centerCommand
                ),
                .init(
                    tab: .right1,
                    systemImage: "tray.full",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/all-tasks/",
                    token: right1Token,
                    command: right1Command
                ),
            ]

        case .owner:
            return [
                .init(
                    tab: .left1,
                    systemImage: "house",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/",
                    token: left1Token,
                    command: left1Command
                ),
                .init(
                    tab: .left2,
                    systemImage: "checklist",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/tasks-today/",
                    token: left2Token,
                    command: left2Command
                ),
                .init(
                    tab: .center,
                    systemImage: "briefcase",
                    isCenter: true,
                    url: "https://stmaryslandscaping.ca/account-workday/",
                    token: centerToken,
                    command: centerCommand
                ),
                .init(
                    tab: .right1,
                    systemImage: "clock.arrow.circlepath",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/task-history/",
                    token: right1Token,
                    command: right1Command
                ),
            ]

        case .menager:
            return [
                .init(
                    tab: .left1,
                    systemImage: "house",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/",
                    token: left1Token,
                    command: left1Command
                ),
                .init(
                    tab: .left2,
                    systemImage: "checklist",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/tasks-today/",
                    token: left2Token,
                    command: left2Command
                ),
                .init(
                    tab: .center,
                    systemImage: "briefcase",
                    isCenter: true,
                    url: "https://stmaryslandscaping.ca/account-workday/",
                    token: centerToken,
                    command: centerCommand
                ),
                .init(
                    tab: .right1,
                    systemImage: "clock.arrow.circlepath",
                    isCenter: false,
                    url: "https://stmaryslandscaping.ca/task-history/",
                    token: right1Token,
                    command: right1Command
                ),
            ]
        }
    }

    // MARK: - Контент вкладок

    @ViewBuilder
    private func tabBody(_ spec: TabSpec) -> some View {
        if spec.tab == .left1 && roleState.mode == .guest {
            NativeGuestHomeView()
        } else if spec.tab == .left1 && roleState.mode == .client {
            NativeClientHomeView()
        } else {
            WebView(
                url: URL(string: spec.url)!,
                apnsToken: push.apnsToken,
                deviceId: push.deviceId,
                biometricEnabled: push.biometricEnabled,
                hasBiometricLogin: push.hasBiometricLogin,
                command: spec.command
            )
            .id(spec.token)
        }
    }

    // MARK: - Иконки вкладок

    private func tabLabel(_ spec: TabSpec) -> some View {
        Label { Text("") } icon: {
            tabIcon(systemName: spec.systemImage, isCenter: spec.isCenter)
        }
        .labelStyle(.iconOnly)
    }

    private func tabIcon(systemName: String, isCenter: Bool) -> some View {
        if isCenter,
           let img = UIImage(systemName: systemImageFallback(systemName))?
            .withTintColor(brand, renderingMode: .alwaysOriginal) {
            return Image(uiImage: img)
        }

        return Image(systemName: systemImageFallback(systemName))
    }

    private func systemImageFallback(_ name: String) -> String {
        name
    }

    // MARK: - Внешний вид

    private func applyTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .white
        appearance.backgroundEffect = nil
        appearance.shadowColor = UIColor.black.withAlphaComponent(0.12)

        appearance.selectionIndicatorImage = UIImage()
        appearance.selectionIndicatorTintColor = .clear

        let item = UITabBarItemAppearance(style: .stacked)
        item.normal.titleTextAttributes = [.foregroundColor: UIColor.clear]
        item.selected.titleTextAttributes = [.foregroundColor: UIColor.clear]
        item.normal.iconColor = blackUnselected
        item.selected.iconColor = blackSelected

        appearance.stackedLayoutAppearance = item
        appearance.inlineLayoutAppearance = item
        appearance.compactInlineLayoutAppearance = item

        let tabBarProxy = UITabBar.appearance()
        tabBarProxy.standardAppearance = appearance
        if #available(iOS 15.0, *) {
            tabBarProxy.scrollEdgeAppearance = appearance
        }
        tabBarProxy.isTranslucent = false
        tabBarProxy.backgroundColor = .white
    }

    // MARK: - Повторное нажатие на вкладку

    private func handleTabReselect(_ tab: Tab, mode: RoleState.Mode) {
        if tab == .right2 {
            showMoreSheet = true
            return
        }

        // Like Apple apps: on another page the tap goes back to the tab's own page
        // (same web view, no blank reload); on that page already it scrolls to the top,
        // so a half filled form is never cleared.
        guard let spec = makeTabs(for: mode).first(where: { $0.tab == tab }),
              let root = URL(string: spec.url) else { return }
        let nav = WebNavigationCommand(id: UUID(), url: root)
        switch tab {
        case .left1:  left1Command  = nav
        case .left2:  left2Command  = nav
        case .center: centerCommand = nav
        case .right1: right1Command = nav
        case .right2: break
        }
    }

    // MARK: - Сброс корня вкладок

    private func resetLeft1ToRoot() {
        left1Command = nil
        left1Token = UUID()
    }

    private func resetLeft2ToRoot() {
        left2Command = nil
        left2Token = UUID()
    }

    private func resetCenterToRoot() {
        centerCommand = nil
        centerToken = UUID()
    }

    private func resetRight1ToRoot() {
        right1Command = nil
        right1Token = UUID()
    }

    private func resetAllTabsToRoot() {
        resetLeft1ToRoot()
        resetLeft2ToRoot()
        resetCenterToRoot()
        resetRight1ToRoot()
    }

    private func resetTabToRoot(_ tab: Tab) {
        switch tab {
        case .left1:
            resetLeft1ToRoot()
        case .left2:
            resetLeft2ToRoot()
        case .center:
            resetCenterToRoot()
        case .right1:
            resetRight1ToRoot()
        case .right2:
            break
        }
    }

    // MARK: - Политика внешних ссылок

    private func isExternalURL(_ url: URL) -> Bool {
        let scheme = (url.scheme ?? "").lowercased()
        if scheme != "http" && scheme != "https" {
            return false
        }

        let host = (url.host ?? "").lowercased()
        if host.isEmpty {
            return false
        }

        if host == allowedHost || host.hasSuffix("." + allowedHost) {
            return false
        }

        return true
    }

    private func openExternally(_ url: URL) {
        DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:])
        }
    }

    private func tabForRoleTransition(from oldMode: RoleState.Mode, to newMode: RoleState.Mode, current: Tab) -> Tab {
        // Login: guest -> authenticated role - open the main account page for the role
        if oldMode == .guest && newMode != .guest {
            return defaultTabForRole(newMode)
        }
        // Logout: any -> guest - go home
        if oldMode != .guest && newMode == .guest {
            return .left1
        }
        // Role switch while already logged in - keep current tab
        switch current {
        case .left1:  return .left1
        case .left2:  return .left2
        case .center: return .center
        case .right1: return .right1
        case .right2: return .left1
        }
    }

    private func defaultTabForRole(_ mode: RoleState.Mode) -> Tab {
        switch mode {
        case .worker:     return .center  // Tasks Today
        case .client:     return .right1  // Account
        case .accountant: return .center  // Workday
        case .admin:      return .center  // Workspace
        case .owner:      return .center  // Workday
        case .menager:    return .center  // Workday
        case .guest:      return .left1
        }
    }

    // MARK: - Push routing

    private func clearNavigationCommands() {
        left1Command = nil
        left2Command = nil
        centerCommand = nil
        right1Command = nil
    }

    /// The one way to open a site URL in the app (push, universal link, widget, shortcut).
    /// A page no tab owns opens over the app for guests and clients (their first tab is native).
    private func openSiteURL(_ url: URL, commandId: UUID = UUID(), mode: RoleState.Mode) {
        if showMoreSheet { showMoreSheet = false }
        let target = SMLRoutes.tab(for: url, mode: mode)
        if target == .left1 && SMLRoutes.hasNativeHome(mode) {
            if SMLRoutes.isHomePath(url) {
                selectProgrammatically(.left1)
            } else {
                mainWindowPage = MainWindowPage(title: SMLRoutes.pageTitle(for: url), url: url)
            }
            return
        }
        let command = WebNavigationCommand(id: commandId, url: url)
        switch target {
        case .left1:  left1Command = command
        case .left2:  left2Command = command
        case .center: centerCommand = command
        case .right1: right1Command = command
        case .right2: return
        }
        selectProgrammatically(target)
    }

    /// Selects a tab without the reset a user tap does. The flag is only set when the
    /// selection really changes, so it can never stay stuck and swallow the next tap.
    private func selectProgrammatically(_ tab: Tab) {
        if selected != tab {
            suppressReloadOnce = true
            selected = tab
        }
        lastNonMoreTab = tab
    }

    // MARK: - Siri Shortcut routing

    private func applySiriRoute(_ route: String) {
        // If mode is guest but there is a persisted role, the session is still
        // loading - defer until onChange(of: roleState.mode) fires with the real role.
        if roleState.mode == .guest,
           UserDefaults.standard.string(forKey: "sml.role.mode") != nil {
            pendingSiriRoute = route
            return
        }
        selectProgrammatically(siriTab(for: route, mode: roleState.mode))
    }

    private func siriTab(for route: String, mode: RoleState.Mode) -> Tab {
        switch route {
        case "workday":
            switch mode {
            case .worker:                       return .left2
            case .accountant, .owner, .menager: return .center
            default:                            return .left1
            }
        case "tasks":
            switch mode {
            case .worker:          return .center
            case .owner, .menager: return .left2
            default:               return .left1
            }
        case "new-request": return (mode == .guest || mode == .client) ? .center : .left1
        case "requests": return mode == .client ? .left2 : .left1
        default:         return .left1
        }
    }

    // MARK: - Widget deep link routing

    private func routeFromIncomingURL(_ url: URL, mode: RoleState.Mode) {
        if url.scheme?.lowercased() == "sml" {
            routeFromWidget(url, mode: mode)
            return
        }

        guard isSMLWebsiteURL(url) else { return }

        // Load immediately for guests as well, while retaining the URL for a
        // signed-in session whose role is still being restored.
        if mode == .guest {
            pendingUniversalLink = url
        }
        applyUniversalLink(url, mode: mode)
    }

    private func isSMLWebsiteURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme) else {
            return false
        }
        let host = url.host?.lowercased()
        return host == "stmaryslandscaping.ca" || host == "www.stmaryslandscaping.ca"
    }

    private func applyUniversalLink(_ url: URL, mode: RoleState.Mode) {
        openSiteURL(url, mode: mode)
    }

    private func routeFromWidget(_ url: URL, mode: RoleState.Mode) {
        guard url.scheme == "sml" else { return }
        let host = url.host ?? ""

        // A signed-in role still restoring: defer until it is known (same as Siri routes).
        // A real guest is routed right away.
        if mode == .guest, UserDefaults.standard.string(forKey: "sml.role.mode") != nil {
            pendingWidgetRoute = host
            return
        }

        applyWidgetRoute(host, mode: mode)
    }

    private func applyWidgetRoute(_ host: String, mode: RoleState.Mode) {
        if let dest = SMLRoutes.url(forAppHost: host) {
            openSiteURL(dest, mode: mode)
        } else {
            if showMoreSheet { showMoreSheet = false }
            selectProgrammatically(.left1)
        }
    }

    private func routeFromPush(_ cmd: PushState.PushOpenCommand, mode: RoleState.Mode) {
        guard let url = cmd.url else { return }

        clearNavigationCommands()

        if isExternalURL(url) {
            if showMoreSheet { showMoreSheet = false }
            needsHomeRefreshAfterExternal = true
            selectProgrammatically(.left1)
            openExternally(url)
            return
        }

        openSiteURL(url, commandId: cmd.id, mode: mode)
    }
}
