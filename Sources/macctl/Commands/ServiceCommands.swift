import ArgumentParser
import Foundation
import MacCtlCore

struct ServiceGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "service",
        abstract: "Inspect launchd agents and daemons (launchctl).",
        subcommands: [Agent.self, Daemon.self]
    )

    struct Agent: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "agent", abstract: "Services in your GUI session (gui/UID).", subcommands: [List.self, Describe.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List services loaded in your session.",
                discussion: "Example: macctl service agent list --filter='running=true label~^com\\.solaegis'")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                if getuid() == 0 {
                    ctx.warning("running as root lists the system domain; use 'macctl service daemon list' for that")
                }
                try ctx.list(LaunchdProvider.list(ctx.runner))
            }
        }

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe one agent (launchctl print gui/UID/LABEL).")
            @Argument(help: "Service label, for example com.apple.Finder.")
            var label: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(LaunchdProvider.describe(ctx.runner, domain: .gui(uid: sessionUID()), label: label))
            }
        }
    }

    struct Daemon: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "daemon", abstract: "Services in the system domain.", subcommands: [List.self, Describe.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "List system daemons.",
                discussion: "Needs root: sudo macctl service daemon list")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try requireRoot("listing system daemons")
                try ctx.list(LaunchdProvider.list(ctx.runner))
            }
        }

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe one daemon (launchctl print system/LABEL).")
            @Argument(help: "Service label, for example com.apple.mDNSResponder.")
            var label: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(LaunchdProvider.describe(ctx.runner, domain: .system, label: label))
            }
        }
    }
}
