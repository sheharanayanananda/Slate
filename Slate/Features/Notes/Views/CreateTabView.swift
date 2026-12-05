//
//  CreateTabView.swift
//  Slate
//
//  Live note editor with dynamic formatting blocks.
//

import SwiftUI
import SwiftData
import UIKit

// MARK: - Create Tab View

struct CreateTabView: View {
    // MARK: - Properties
    @State private var text: String = ""
    @State private var blockItems: [NoteBlockItem] = []
    @State private var focusedBlockID: UUID? = nil
    @State private var cursorPosition: Int? = nil
    @State private var selectedBlockID: UUID? = nil
    
    @Binding var editingNote: SlateModel?
    @Binding var activeTab: ContentView.TabIdentifier

    @Environment(\.modelContext) private var context
    @State private var wasTitlePreGenerated: Bool = false
    @State private var autoSaveTask: Task<Void, Never>? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach($blockItems) { $item in
                        Group {
                            if item.isSpecial {
                                SpecialBlockWrapper(
                                    isSelected: selectedBlockID == item.id,
                                    onTap: {
                                        selectedBlockID = item.id
                                        focusedBlockID = nil
                                    },
                                    onBackspace: {
                                        handleDeleteSpecialBlock(id: item.id)
                                    }
                                ) {
                                    // Render formatted premium components natively inside editor!
                                    SlateBlockView(block: item.block)
                                }
                            } else {
                                NativeTextView(
                                    id: item.id,
                                    text: $item.rawText,
                                    focusedBlockID: $focusedBlockID,
                                    cursorPosition: $cursorPosition,
                                    onEditingEnded: { handleEditingEnded() },
                                    onBackspaceAtStart: {
                                        handleBackspaceAtStart(item: item)
                                    },
                                    onDeleteAtEnd: {
                                        handleDeleteAtEnd(item: item)
                                    }
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .simultaneousGesture(TapGesture().onEnded {
                                    selectedBlockID = nil
                                })
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
        }
        .onAppear {
            loadNote(editingNote)
        }
        .onDisappear {
            autoSaveImmediately()
        }
        .onChange(of: editingNote) { _, newValue in
            loadNote(newValue)
        }
        .onChange(of: blockItems) { _, _ in
            scheduleAutoSave()
        }
        .navigationTitle(navTitle)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(action: finishEditing) {
                    Image(systemName: "checkmark")
                }
                .accessibilityLabel("Done")
            }
        }
    }

    private var navTitle: String {
        if editingNote == nil || editingNote?.modelContext == nil { return "New Note" }
        let t = editingNote?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return t.isEmpty ? "Edit Note" : t
    }
}

// MARK: - Main Functions

extension CreateTabView {
    private func scheduleAutoSave() {
        autoSaveTask?.cancel()
        autoSaveTask = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                saveCurrentChanges()
            }
        }
    }

    private func autoSaveImmediately() {
        autoSaveTask?.cancel()
        autoSaveTask = nil
        saveCurrentChanges()
    }

    private func finishEditing() {
        autoSaveImmediately()
        reset()
        activeTab = .notes
    }

    private func saveCurrentChanges() {
        let combined = NoteBlockUtility.combineBlockItems(blockItems)
        text = combined
        let trimmedDesc = combined.trimmingCharacters(in: .whitespacesAndNewlines)

        // If editing an existing note
        if let note = editingNote, note.modelContext != nil {
            note.desc = combined
            if note.title.isEmpty || note.title == "New Note" {
                let initialTitle = generateInitialTitle(from: trimmedDesc)
                if !initialTitle.isEmpty {
                    note.title = initialTitle
                }
            }
            try? context.save()
            return
        }

        // If it's a new note and user has typed content, create and persist it
        if !trimmedDesc.isEmpty {
            let initialTitle = generateInitialTitle(from: trimmedDesc)
            let newNote = SlateModel(title: initialTitle, desc: combined)
            context.insert(newNote)
            try? context.save()
            editingNote = newNote

            if !wasTitlePreGenerated {
                Task { await generateTitleInBackground(for: newNote, content: trimmedDesc) }
            }
        }
    }

}

// MARK: - Supporting Functions

extension CreateTabView {
    private func reset() {
        autoSaveTask?.cancel()
        autoSaveTask = nil
        text = ""
        blockItems = []
        focusedBlockID = nil
        cursorPosition = nil
        selectedBlockID = nil
        editingNote = nil
    }

    private func loadNote(_ note: SlateModel?) {
        autoSaveTask?.cancel()
        autoSaveTask = nil
        if let note = note {
            text = note.desc
            blockItems = NoteBlockUtility.splitIntoBlockItems(note.desc)
            wasTitlePreGenerated = !note.title.isEmpty && note.title != "New Note"
        } else {
            text = ""
            blockItems = NoteBlockUtility.splitIntoBlockItems("")
            wasTitlePreGenerated = false
        }
    }

    private func handleEditingEnded() {
        let combined = NoteBlockUtility.combineBlockItems(blockItems)
        text = combined
        withAnimation(.easeInOut(duration: 0.25)) {
            blockItems = NoteBlockUtility.splitIntoBlockItems(combined)
        }
        autoSaveImmediately()
    }

    private func generateInitialTitle(from text: String) -> String {
        let cleaned = text.trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespacesAndNewlines))
        let words = cleaned.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
        let firstThree = words.prefix(3).joined(separator: " ")
        return firstThree.isEmpty ? "New Note" : firstThree
    }

    private func generateTitleInBackground(for note: SlateModel, content: String) async {
        do {
            let client = OllamaClient()
            let title = try await client.generate(prompt: content, system: SystemPrompts.titleGeneration)
            let trimmedTitle = title.replacingOccurrences(of: "\r", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty {
                await MainActor.run {
                    note.title = trimmedTitle
                    try? note.modelContext?.save()
                }
            }
        } catch {
            print("Failed to generate title: \(error.localizedDescription)")
        }
    }
}

// MARK: - Special Block Deletion & Merging Helpers

extension CreateTabView {
    private func handleBackspaceAtStart(item: NoteBlockItem) {
        guard let index = blockItems.firstIndex(where: { $0.id == item.id }) else { return }
        guard index > 0 else { return }
        
        let precedingIndex = index - 1
        let precedingItem = blockItems[precedingIndex]
        
        if precedingItem.isSpecial {
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            
            withAnimation(.easeInOut(duration: 0.2)) {
                _ = blockItems.remove(at: precedingIndex)
            }
            
            let newPrecedingIndex = precedingIndex - 1
            if newPrecedingIndex >= 0 {
                let aboveItem = blockItems[newPrecedingIndex]
                if !aboveItem.isSpecial {
                    let currentBlockIndex = precedingIndex
                    let currentItem = blockItems[currentBlockIndex]
                    
                    let originalLength = aboveItem.rawText.count
                    let mergedText = aboveItem.rawText + (currentItem.rawText.isEmpty ? "" : "\n" + currentItem.rawText)
                    
                    blockItems[newPrecedingIndex].rawText = mergedText
                    blockItems.remove(at: currentBlockIndex)
                    
                    focusedBlockID = aboveItem.id
                    cursorPosition = originalLength
                } else {
                    focusedBlockID = item.id
                    cursorPosition = 0
                }
            } else {
                focusedBlockID = item.id
                cursorPosition = 0
            }
            
            text = NoteBlockUtility.combineBlockItems(blockItems)
        }
    }
    
    private func handleDeleteAtEnd(item: NoteBlockItem) {
        guard let index = blockItems.firstIndex(where: { $0.id == item.id }) else { return }
        guard index < blockItems.count - 1 else { return }
        
        let succeedingIndex = index + 1
        let succeedingItem = blockItems[succeedingIndex]
        
        if succeedingItem.isSpecial {
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            
            withAnimation(.easeInOut(duration: 0.2)) {
                _ = blockItems.remove(at: succeedingIndex)
            }
            
            if succeedingIndex < blockItems.count {
                let belowItem = blockItems[succeedingIndex]
                if !belowItem.isSpecial {
                    let originalLength = item.rawText.count
                    let mergedText = item.rawText + (belowItem.rawText.isEmpty ? "" : "\n" + belowItem.rawText)
                    
                    blockItems[index].rawText = mergedText
                    blockItems.remove(at: succeedingIndex)
                    
                    focusedBlockID = item.id
                    cursorPosition = originalLength
                } else {
                    focusedBlockID = item.id
                    cursorPosition = item.rawText.count
                }
            } else {
                focusedBlockID = item.id
                cursorPosition = item.rawText.count
            }
            
            text = NoteBlockUtility.combineBlockItems(blockItems)
        }
    }
    
    private func handleDeleteSpecialBlock(id: UUID) {
        guard let index = blockItems.firstIndex(where: { $0.id == id }) else { return }
        let item = blockItems[index]
        guard item.isSpecial else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        selectedBlockID = nil
        
        var targetFocusBlockID: UUID? = nil
        var targetCursorPos: Int? = nil
        
        let hasAboveText = index > 0 && !blockItems[index - 1].isSpecial
        let hasBelowText = index < blockItems.count - 1 && !blockItems[index + 1].isSpecial
        
        if hasAboveText && hasBelowText {
            let aboveItem = blockItems[index - 1]
            let belowItem = blockItems[index + 1]
            let originalLength = aboveItem.rawText.count
            let mergedText = aboveItem.rawText + (belowItem.rawText.isEmpty ? "" : "\n" + belowItem.rawText)
            
            blockItems[index - 1].rawText = mergedText
            blockItems.remove(at: index + 1)
            blockItems.remove(at: index)
            
            targetFocusBlockID = aboveItem.id
            targetCursorPos = originalLength
        } else if hasAboveText {
            targetFocusBlockID = blockItems[index - 1].id
            targetCursorPos = blockItems[index - 1].rawText.count
            blockItems.remove(at: index)
        } else if hasBelowText {
            targetFocusBlockID = blockItems[index + 1].id
            targetCursorPos = 0
            blockItems.remove(at: index)
        } else {
            blockItems.remove(at: index)
        }
        
        if blockItems.isEmpty {
            let newTextItem = NoteBlockItem(isSpecial: false, rawText: "", block: .paragraph(""))
            blockItems.append(newTextItem)
            targetFocusBlockID = newTextItem.id
            targetCursorPos = 0
        }
        
        if let focusID = targetFocusBlockID {
            focusedBlockID = focusID
            cursorPosition = targetCursorPos
        }
        
        text = NoteBlockUtility.combineBlockItems(blockItems)
    }
}
