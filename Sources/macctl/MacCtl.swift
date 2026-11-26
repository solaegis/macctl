import ArgumentParser
import MacCtlCore

@main
struct MacCtl: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "macctl",
        abstract: "Manage macOS from the command line with one consistent grammar.",
        discussion: """
        Commands follow the gcloud grammar: macctl GROUP RESOURCE VERB [ARGS] [FLAGS].

        Every list and describe command accepts --format (json, yaml, table, value),
        and list commands accept --filter and --limit. Defaults come from the active
        configuration (see 'macctl config --help').

        Examples:
          macctl system hardware describe
          macctl disk volume list --filter='kind=apfs-volume mounted=true'
          macctl network service list --format='value(name,device)'
          macctl security signature describe /Applications/Safari.app --format=json
          macctl focus status describe
          macctl focus mode activate Work --dry-run
        """,
        version: MacCtlVersion.current,
        subcommands: [
            ConfigGroup.self,
            SystemGroup.self,
            DiskGroup.self,
            PowerGroup.self,
            NetworkGroup.self,
            ServiceGroup.self,
            SecurityGroup.self,
            FocusGroup.self,
            InfoCommand.self,
        ]
    )
}
