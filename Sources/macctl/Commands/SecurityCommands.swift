import ArgumentParser
import MacCtlCore

extension SecurityProvider.AssessmentType: ExpressibleByArgument {}

struct SecurityGroup: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "security",
        abstract: "Inspect Gatekeeper, code signatures, FileVault, SIP, and signing identities.",
        subcommands: [Gatekeeper.self, Signature.self, FileVault.self, SIP.self, Identity.self]
    )

    struct Gatekeeper: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "gatekeeper", abstract: "Gatekeeper status and assessments (spctl).",
            subcommands: [Describe.self, Assess.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe whether Gatekeeper assessments are enabled.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(SecurityProvider.gatekeeper(ctx.runner)) }
        }

        struct Assess: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Assess whether Gatekeeper would allow an app, installer, or file.",
                discussion: "Read-only. Exits 0 whether or not the item is accepted; check the accepted field.")
            @Argument(help: "Path to an app bundle, installer package, or document.")
            var path: String
            @Option(help: "Assessment type: execute (apps), install (pkg), or open (documents).")
            var type: SecurityProvider.AssessmentType = .execute
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(SecurityProvider.assess(ctx.runner, path: path, type: type))
            }
        }
    }

    struct Signature: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "signature", abstract: "Code signatures (codesign).", subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(
                abstract: "Describe and verify the code signature of an app or binary.")
            @Argument(help: "Path to an app bundle or executable.")
            var path: String
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws {
                try ctx.describe(SecurityProvider.signature(ctx.runner, path: path))
            }
        }
    }

    struct FileVault: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "filevault", abstract: "FileVault disk encryption (fdesetup).", subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe whether FileVault is on.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(SecurityProvider.fileVault(ctx.runner)) }
        }
    }

    struct SIP: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "sip", abstract: "System Integrity Protection (csrutil).", subcommands: [Describe.self])

        struct Describe: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "Describe whether SIP is enabled.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.describe(SecurityProvider.sip(ctx.runner)) }
        }
    }

    struct Identity: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "identity", abstract: "Code-signing identities in your keychains (security).",
            subcommands: [List.self])

        struct List: MacCtlCommand {
            static let configuration = CommandConfiguration(abstract: "List valid code-signing identities.")
            @OptionGroup var globals: GlobalOptions
            func execute(_ ctx: Context) throws { try ctx.list(SecurityProvider.identities(ctx.runner)) }
        }
    }
}
