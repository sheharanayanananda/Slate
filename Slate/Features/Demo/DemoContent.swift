import Foundation
import SwiftData

struct DemoNote: Identifiable {
    let id: String
    let title: String
    let content: String

    static let showcase = DemoNote(
        id: "demo-note-showcase",
        title: "Slate formatting showcase",
        content: """
        # A note that shows what Slate can do

        Capture an idea, then give it structure with **bold text**, *emphasis*, and inline `code`.

        ## Plan for the launch
        - [x] Sketch the first-run experience
        - [ ] Review the onboarding copy
        - Share the preview with the team

        1. Capture the idea
        2. Shape it into a plan
        3. Turn the plan into action

        > Good notes make the next step easier to see.

        > [!TIP]
        > Keep each section focused on one thought.

        | Preset | Best for | Style |
        | --- | --- | --- |
        | Slate Flash | Daily tasks | Fast |
        | Slate Creative | Brainstorming | Imaginative |
        | Slate Pro | Deep work | Detailed |

        ```swift
        let nextStep = "Make the idea real"
        print(nextStep)
        ```

        The equation below is rendered with LaTeX.

        $$E = mc^2$$

        ---

        """
    )

    static let meetingNotes = DemoNote(
        id: "demo-note-meeting",
        title: "Product check-in",
        content: """
        ## Product check-in

        **Goal:** make the first impression feel calm, capable, and personal.

        - Home should feel ready for a fresh thought
        - Chat should make each preset feel distinct
        - Markdown should stay readable in every context

        > [!IMPORTANT]
        > Keep each sample focused and useful alongside your own notes.

        **Success looks like:** a clear next step after every conversation.
        """
    )

    static let all: [DemoNote] = [showcase, meetingNotes]

    static func note(withID id: String) -> DemoNote {
        all.first(where: { $0.id == id }) ?? showcase
    }
}

enum DemoContent {
    static let booleanAlgebraSessionID = UUID(uuidString: "D3A00000-0000-4000-8000-000000000004")!
    static let booleanAlgebraSession = ChatSession(
        id: booleanAlgebraSessionID,
        title: "Boolean Algebra",
        messages: [
            OllamaChatMessage(
                id: "demo-boolean-algebra-user",
                role: "user",
                content: "Can you give me a compact guide to Boolean algebra, including its basic laws and how they map to logic gates?"
            ),
            OllamaChatMessage(
                id: "demo-boolean-algebra-assistant",
                role: "assistant",
                content: """
                # Boolean Algebra

                Boolean algebra works with **true/false values** (`1` and `0`) and operations that combine them. It is the language behind digital logic.

                ## Core operations
                - **AND** (`A ∧ B`) is true only when both inputs are true.
                - **OR** (`A ∨ B`) is true when at least one input is true.
                - **NOT** (`¬A`) flips the input.

                1. Start with two input values, `A` and `B`.
                2. Apply an operation such as AND or OR.
                3. Read the result as a single Boolean value.

                - [x] `A ∧ 1 = A` (identity)
                - [ ] `A ∨ 0 = A` (identity)
                - [ ] `A ∧ ¬A = 0` (complement)

                A useful simplification is **De Morgan's law**: `¬(A ∧ B) = ¬A ∨ ¬B`.

                ```text
                AND:  A ─┐
                         ├─ AND ── Y
                      B ─┘
                ```

                | Law | AND form | OR form |
                | --- | --- | --- |
                | Identity | A ∧ 1 = A | A ∨ 0 = A |
                | Complement | A ∧ ¬A = 0 | A ∨ ¬A = 1 |
                | Idempotent | A ∧ A = A | A ∨ A = A |

                > Think of each expression as a small circuit: the same rules simplify both algebra and hardware.

                > [!TIP]
                > When simplifying, look for a variable paired with its complement first.

                For two inputs, the AND operation is true only for the `1, 1` row:

                $$Y = A \\land B$$

                ---

                <genui>
                {
                  "type": "quick_actions",
                  "title": "Explore Boolean algebra",
                  "actions": [
                    {"label": "Show a truth table", "action": "Show the truth table for AND, OR, and NOT."},
                    {"label": "Try a simplification", "action": "Give me a Boolean expression to simplify."}
                  ]
                }
                </genui>
                """
            )
        ],
        lastUpdated: Date(),
        preset: .slateFlash
    )

    static func addingBooleanAlgebraSession(to sessions: [ChatSession]) -> [ChatSession] {
        guard !sessions.contains(where: { $0.id == booleanAlgebraSessionID }) else {
            return sessions
        }
        return sessions + [booleanAlgebraSession]
    }
}

enum DemoContentSeedError: LocalizedError {
    case chatPersistenceFailed

    var errorDescription: String? {
        switch self {
        case .chatPersistenceFailed:
            return "The sample Boolean Algebra chat couldn't be saved to chat history."
        }
    }
}

@MainActor
enum DemoContentSeeder {
    static let notesSeededKey = "demo_mode_sample_notes_seeded_v1"
    static let chatSeededKey = "demo_mode_boolean_algebra_chat_seeded_v1"

    static func seedNotes(in context: ModelContext, defaults: UserDefaults = .standard) throws {
        guard !defaults.bool(forKey: notesSeededKey) else { return }

        let existingIDs = Set(try context.fetch(FetchDescriptor<SlateModel>()).map(\.id))
        for sample in DemoNote.all where !existingIDs.contains(sample.id) {
            context.insert(SlateModel(id: sample.id, title: sample.title, desc: sample.content))
        }

        try context.save()
        defaults.set(true, forKey: notesSeededKey)
    }
}
