//
//  ContentView.swift
//  Slate
//
//  Created by Thineth Shehara on 2026-02-07.
//

import SwiftUI
import SwiftData

struct ContentView: View {

    enum TabIdentifier: Hashable {
        case notes, create, intelligence, settings
    }

    @State private var activeTab: TabIdentifier = .notes
    @State private var editingNote: SlateModel? = nil
    @State private var showSettings = false
    @State private var showChatView = false
    @State private var unreadNotesCount = 0
    @State private var demoContentError: String?

    @State private var settingsViewModel = SettingsViewModel()
    @AppStorage("demo_mode_enabled") private var demoModeEnabled = false

    @Environment(\.modelContext) private var context

    //----------------- Start of UI Code -----------------//
    var body: some View {
        ZStack {
            TabView(selection: $activeTab) {
                Tab("Home", systemImage: "house", value: .notes) {
                    NavigationStack {
                        SlateTabView(
                            onOpenSettings: {
                                HapticManager.trigger(.medium)
                                showSettings = true
                            },
                            onCreate: {
                                editingNote = nil
                                activeTab = .create
                            },
                            onSelect: { note in
                                editingNote = note
                                activeTab = .create
                            }
                        )
                    }
                }
                .badge(unreadNotesCount > 0 ? Text("\(unreadNotesCount)") : nil)

                Tab((editingNote == nil || editingNote?.modelContext == nil) ? "New" : "Edit", systemImage: (editingNote == nil || editingNote?.modelContext == nil) ? "plus" : "pencil", value: .create) {
                    NavigationStack {
                        CreateTabView(
                            editingNote: $editingNote,
                            activeTab: $activeTab
                        )
                    }
                }

                Tab("Slate", systemImage: "snowflake", value: .intelligence, role: .search) {
                    Color.clear
                }

            }
            .fullScreenCover(isPresented: $showSettings) {
                NavigationStack {
                    SettingsView(viewModel: settingsViewModel)
                }
            }
            .fullScreenCover(isPresented: $showChatView, onDismiss: {
                if activeTab == .intelligence {
                    activeTab = .notes
                }
            }) {
                NavigationStack {
                    ChatView(activeTab: $activeTab)
                }
            }
        }
        .onChange(of: activeTab) { oldValue, newValue in
            if newValue == .notes {
                unreadNotesCount = 0
            }
            if newValue == .intelligence {
                HapticManager.trigger(.medium)
                showChatView = true
            } else if oldValue == .intelligence {
                HapticManager.trigger(.light)
                showChatView = false
            }
        }
        .onChange(of: demoModeEnabled) { _, isEnabled in
            if isEnabled {
                seedDemoContentIfNeeded()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("PulseNotesTab"))) { _ in
            if activeTab != .notes {
                unreadNotesCount += 1
            }
        }
        .task {
            if demoModeEnabled {
                seedDemoContentIfNeeded()
            }
        }
        .alert("Couldn't Add Sample Content", isPresented: Binding(
            get: { demoContentError != nil },
            set: { if !$0 { demoContentError = nil } }
        )) {
            Button("OK", role: .cancel) {
                demoContentError = nil
            }
        } message: {
            Text(demoContentError ?? "An unknown error occurred.")
        }
    }

    @MainActor
    private func seedDemoContentIfNeeded() {
        do {
            try DemoContentSeeder.seedNotes(in: context)
            try ChatManager.shared.seedBooleanAlgebraSessionIfNeeded()
        } catch {
            demoContentError = error.localizedDescription
        }
    }
}
