import ArgumentParser
import Foundation
import MacCtlCore

struct FocusGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "focus",
        abstract: "Inspect and switch Focus modes (Do Not Disturb JSON DB + Shortcuts).",
        discussion: """
        Read path uses ~/Library/DoNotDisturb/DB (often needs Full Disk Access).
        Activate/clear/restore run user Shortcuts by UUID from
        ~/.config/macctl/focus_shortcuts. Create one Shortcuts shortcut per mode
        (Set Focus) plus a Turn Off Focus shortcut, then map them with
        'macctl focus shortcut set'.
        """,
        subcommands: [Mode.self, Status.self, Stack.self, Shortcut.self]
    )

    // MARK: - mode

    struct Mode: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "mode",
            abstract: "Focus modes configured on this Mac.",
            subcommands: [List.self, Describe.self, Activate.self, Clear.self]
        )

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List Focus modes.",
                discussion: "Example: macctl focus mode list --format='table(mode_identifier,name,active)'")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.list(FocusProvider.modes())
            }
        }

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Describe one Focus mode by mode_identifier or unique name.")
            @Argument(help: "mode_identifier or unique display name.")
            var mode: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(FocusProvider.mode(mode))
            }
        }

        struct Activate: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Activate a Focus mode (pushes the previous mode onto the restore stack).",
                discussion: """
                Requires a Shortcuts UUID mapped for MODE. Use --dry-run to print the
                shortcuts run command without changing Focus or the stack.
                """)
            @Argument(help: "mode_identifier or unique display name.")
            var mode: String
            @Flag(name: .customLong("dry-run"), help: "Print the backing shortcuts command and exit.")
            var dryRun = false
            @OptionGroup var globals: GlobalOptions

            func execute(_ ctx: Context) throws {
                let target = try FocusProvider.mode(mode)
                guard let identifier = target["mode_identifier"]?.text, !identifier.isEmpty else {
                    throw MacCtlError.invalidArgument("focus mode is missing mode_identifier")
                }
                let status = try FocusProvider.status()
                let currentlyActive = status["active"]?.text == "true"
                let currentID = currentlyActive ? status["mode_identifier"]?.text : nil
                if currentlyActive, currentID == identifier {
                    ctx.info("Focus mode '\(identifier)' is already active.")
                    try ctx.describe(target)
                    return
                }

                let shortcuts = FocusShortcutStore()
                let uuid = try shortcuts.uuid(for: identifier)
                let command = "shortcuts run \(uuid)"
                if dryRun {
                    ctx.info("dry-run: \(command)")
                    try ctx.describe([
                        "dry_run": .bool(true),
                        "action": "activate",
                        "mode_identifier": .string(identifier),
                        "shortcut_uuid": .string(uuid),
                        "command": .string(command),
                        "would_push": currentlyActive ? Value(currentID) : .null,
                    ])
                    return
                }

                let stack = FocusStackStore()
                try stack.push(modeIdentifier: currentlyActive ? currentID : nil)
                try FocusMutation.runShortcut(uuid, runner: ctx.runner)
                let updated = try FocusProvider.mode(identifier)
                try ctx.describe(updated)
                ctx.info("Activated focus mode '\(identifier)'.")
            }
        }

        struct Clear: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Turn Focus off (pushes the previous mode onto the restore stack).",
                discussion: "Requires the reserved 'clear' shortcut mapping.")
            @Flag(name: .customLong("dry-run"), help: "Print the backing shortcuts command and exit.")
            var dryRun = false
            @OptionGroup var globals: GlobalOptions

            func execute(_ ctx: Context) throws {
                let status = try FocusProvider.status()
                let currentlyActive = status["active"]?.text == "true"
                if !currentlyActive {
                    ctx.info("Focus is already off.")
                    try ctx.describe(status)
                    return
                }
                let currentID = status["mode_identifier"]?.text
                let shortcuts = FocusShortcutStore()
                let uuid = try shortcuts.uuid(for: FocusShortcutStore.clearKey)
                let command = "shortcuts run \(uuid)"
                if dryRun {
                    ctx.info("dry-run: \(command)")
                    try ctx.describe([
                        "dry_run": .bool(true),
                        "action": "clear",
                        "mode_identifier": .null,
                        "shortcut_uuid": .string(uuid),
                        "command": .string(command),
                        "would_push": Value(currentID),
                    ])
                    return
                }

                let stack = FocusStackStore()
                try stack.push(modeIdentifier: currentID)
                try FocusMutation.runShortcut(uuid, runner: ctx.runner)
                try ctx.describe(FocusProvider.status())
                ctx.info("Cleared focus mode.")
            }
        }
    }

    // MARK: - status

    struct Status: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "status",
            abstract: "Current Focus state.",
            subcommands: [Describe.self]
        )

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe the active Focus mode, or inactive when none.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(FocusProvider.status())
            }
        }
    }

    // MARK: - stack

    struct Stack: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "stack",
            abstract: "Restore stack of previous Focus modes (oldest first).",
            subcommands: [List.self, Restore.self]
        )

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List stacked Focus modes (oldest first; restore pops the last entry).")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.list(FocusStackStore().list())
            }
        }

        struct Restore: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Pop the stack and activate that Focus mode (or clear if the entry was inactive).")
            @Flag(name: .customLong("dry-run"), help: "Print the backing shortcuts command and exit.")
            var dryRun = false
            @OptionGroup var globals: GlobalOptions

            func execute(_ ctx: Context) throws {
                let stack = FocusStackStore()
                let entries = try stack.list()
                guard let top = entries.last else {
                    throw MacCtlError.notFound(kind: "focus stack entry", name: "top")
                }
                let previous = top["mode_identifier"]
                let previousID: String? = {
                    guard let previous, previous != .null else { return nil }
                    let text = previous.text
                    return text.isEmpty ? nil : text
                }()

                let shortcuts = FocusShortcutStore()
                let mapKey = previousID ?? FocusShortcutStore.clearKey
                let uuid = try shortcuts.uuid(for: mapKey)
                let command = "shortcuts run \(uuid)"
                if dryRun {
                    ctx.info("dry-run: \(command)")
                    try ctx.describe([
                        "dry_run": .bool(true),
                        "action": "restore",
                        "mode_identifier": previousID.map(Value.string) ?? .null,
                        "shortcut_uuid": .string(uuid),
                        "command": .string(command),
                    ])
                    return
                }

                _ = try stack.pop()
                try FocusMutation.runShortcut(uuid, runner: ctx.runner)
                let status = try FocusProvider.status()
                try ctx.describe(status)
                if let previousID {
                    ctx.info("Restored focus mode '\(previousID)'.")
                } else {
                    ctx.info("Restored Focus off.")
                }
            }
        }
    }

    // MARK: - shortcut

    struct Shortcut: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "shortcut",
            abstract: "Map Focus mode identifiers to Shortcuts UUIDs.",
            discussion: """
            Run 'shortcuts list --show-identifiers' to find UUIDs. The reserved
            key 'clear' maps the Turn Off Focus shortcut.
            """,
            subcommands: [List.self, Set.self, Unset.self]
        )

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List Focus shortcut mappings.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.list(FocusShortcutStore().list())
            }
        }

        struct Set: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Map a mode_identifier (or 'clear') to a Shortcuts UUID.")
            @Argument(help: "mode_identifier, or 'clear' for Turn Off Focus.")
            var mode: String
            @Argument(help: "Shortcuts UUID from 'shortcuts list --show-identifiers'.")
            var uuid: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                let store = FocusShortcutStore()
                try store.set(mode, uuid: uuid)
                try ctx.describe([
                    "mode_identifier": .string(mode),
                    "shortcut_uuid": .string(uuid.trimmingCharacters(in: .whitespacesAndNewlines)),
                ])
                ctx.info("Mapped focus shortcut [\(mode)].")
            }
        }

        struct Unset: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Remove a Focus shortcut mapping.")
            @Argument(help: "mode_identifier or 'clear'.")
            var mode: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try FocusShortcutStore().unset(mode)
                ctx.info("Unset focus shortcut [\(mode)].")
            }
        }
    }
}

enum FocusMutation {
    static func runShortcut(_ uuid: String, runner: CommandRunner) throws {
        _ = try runner.checked("shortcuts", ["run", uuid])
    }
}
