//
//  NativeClientHomeView.swift
//  SML
//
//  Native home for signed-in clients: quick access to every client account section.
//  Same palette, type and spacing as NativeGuestHomeView; Android native_client_home.xml
//  is the 1:1 copy of this screen.
//

import SwiftUI
import UIKit

// MARK: - Tab switch helper

private func open(_ tab: Tab) {
    NotificationCenter.default.post(
        name: .smlSwitchTab,
        object: nil,
        userInfo: ["tab": tab.rawValue]
    )
}

// MARK: - Open a page over the app (MainWindowPage)

private func openPage(title: String, urlString: String) {
    guard let url = URL(string: urlString) else { return }
    NotificationCenter.default.post(
        name: .smlPresentMainWindowPage,
        object: nil,
        userInfo: ["title": title, "url": url]
    )
}

// MARK: - Main view

struct NativeClientHomeView: View {

    // Website design tokens (same as the guest home)
    private let bg        = Color(red: 243/255, green: 240/255, blue: 232/255) // #F3F0E8
    private let surface   = Color(red: 247/255, green: 243/255, blue: 234/255) // #F7F3EA
    private let ink       = Color(red: 18/255,  green: 22/255,  blue: 18/255)  // #121612
    private let brand     = Color(red: 67/255,  green: 130/255, blue: 57/255)  // #438239
    private let brandDark = Color(red: 30/255,  green: 80/255,  blue: 25/255)  // #1E5019

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                headerSection
                quickActionsSection
                secondaryActionsSection
                contactSection
            }
        }
        .background(bg)
        .smlSolidStatusBar()
        .tint(brand)
    }

    // MARK: - Header

    private var headerSection: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [brandDark, brand],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color.white.opacity(0.05))
                .frame(width: 240, height: 240)
                .offset(x: 170, y: -70)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Image("SMLLeaf")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 28, height: 28)
                    Text("St. Marys Landscaping")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                }

                Spacer().frame(height: 18)

                Text("My Account")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)

                Spacer().frame(height: 6)

                Text("Your requests, services and properties.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.80))
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 26)
        }
        .frame(height: 180)
        .clipped()
    }

    // MARK: - Quick access (2 x 2 grid)

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Quick Access")

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                quickCard(icon: "list.bullet.clipboard", title: "My Requests", subtitle: "View & track projects") {
                    open(.left2)
                }
                quickCard(icon: "paperplane", title: "New Request", subtitle: "Start a new service") {
                    open(.center)
                }
                quickCard(icon: "clock.arrow.circlepath", title: "Order History", subtitle: "Completed services") {
                    openPage(title: "Order History", urlString: "https://stmaryslandscaping.ca/order-history/")
                }
                quickCard(icon: "mappin.and.ellipse", title: "My Addresses", subtitle: "Manage properties") {
                    openPage(title: "Addresses", urlString: "https://stmaryslandscaping.ca/account-addresses/")
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(ink)
            .padding(.horizontal, 20)
            .padding(.top, 24)
    }

    private func quickCard(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                iconTile(icon, size: 42, glyph: 18)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ink)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(ink.opacity(0.54))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
            .background(surface)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(ink.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(SMLPressStyle())
    }

    private func iconTile(_ icon: String, size: CGFloat, glyph: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(brand.opacity(0.12))
                .frame(width: size, height: size)
            Image(systemName: icon)
                .font(.system(size: glyph, weight: .medium))
                .foregroundStyle(brand)
        }
    }

    // MARK: - Account rows

    private var secondaryActionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Account")

            VStack(spacing: 0) {
                secondaryRow(icon: "person.crop.circle", title: "Account Details") {
                    openPage(title: "Account Details", urlString: "https://stmaryslandscaping.ca/account/")
                }
                Rectangle()
                    .fill(ink.opacity(0.08))
                    .frame(height: 1)
                    .padding(.leading, 62)
                secondaryRow(icon: "exclamationmark.bubble", title: "Support / Report") {
                    openPage(title: "Support", urlString: "https://stmaryslandscaping.ca/account-report/")
                }
            }
            .background(surface)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(ink.opacity(0.08), lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
    }

    private func secondaryRow(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                iconTile(icon, size: 34, glyph: 15)

                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(ink)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.35))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
        }
        .buttonStyle(SMLPressStyle())
    }

    // MARK: - Contact (same block as the guest home)

    private var contactSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                contactBtn(icon: "phone.fill", label: "(519) 284-3111") {
                    if let url = URL(string: "tel:+15192843111") { UIApplication.shared.open(url) }
                }
                Rectangle()
                    .fill(ink.opacity(0.10))
                    .frame(width: 1, height: 28)
                contactBtn(icon: "envelope.fill", label: "info@stmaryslandscaping.ca") {
                    if let url = URL(string: "mailto:info@stmaryslandscaping.ca") { UIApplication.shared.open(url) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)

            Text("Licensed and insured · St. Marys & surrounding areas")
                .font(.system(size: 11))
                .foregroundStyle(ink.opacity(0.38))
                .multilineTextAlignment(.center)
                .padding(.bottom, 28)
        }
        .background(surface)
        .overlay(Rectangle().fill(ink.opacity(0.08)).frame(height: 1), alignment: .top)
    }

    private func contactBtn(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(brand)
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(SMLPressStyle())
        .frame(maxWidth: .infinity)
    }
}
