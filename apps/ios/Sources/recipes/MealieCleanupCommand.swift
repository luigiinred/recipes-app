import ArgumentParser
import Foundation
import RecipeKit

struct MealieCleanupCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mealie-cleanup",
        abstract: "Find, and optionally delete, placeholder recipes that failed Mealie syncs left behind.",
        discussion: """
        Lists recipes in Mealie that still hold Mealie's default content ("1 Cup Flour") and whose real recipe \
        (same name, ignoring "(2)" suffixes) is also there. Nothing changes unless you pass --delete, which \
        needs --backup: every recipe is written to that file before the first deletion. Placeholders with no \
        real recipe of that name are listed but never deleted. Afterwards, run `recipes mealie` to carry the \
        deletions to this library (it may need --allow-mass-deletion).
        """
    )

    @Option(name: .long, help: "Mealie address. Defaults to MEALIE_URL.")
    var server: String?
    @Flag(name: .long, help: "Delete the duplicates listed. Requires --backup.")
    var delete = false
    @Option(name: .long, help: "File to write a full backup of every Mealie recipe to, before deleting.")
    var backup: String?
    @Flag(name: .long, help: "Output the plan as JSON.")
    var json = false

    func validate() throws {
        if delete, backup == nil { throw ValidationError("--delete needs --backup <file> so nothing is lost.") }
    }

    func run() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let address = server ?? environment["MEALIE_URL"], let url = MealieClient.normalizedServer(address) else {
            throw ValidationError("Give the Mealie address with --server or MEALIE_URL (http:// or https://).")
        }
        guard let token = environment["MEALIE_TOKEN"], !token.isEmpty else {
            throw ValidationError("Set MEALIE_TOKEN to an API token from Mealie (your profile, API Tokens).")
        }
        let cleanup = MealieCleanup(api: MealieClient(server: url, token: token))
        let (plan, raw) = try await cleanup.plan()
        if json { try printJSON(plan) } else {
            print("\(plan.total) recipes in Mealie")
            print("  \(plan.duplicates.count) untouched placeholders with a real recipe of the same name")
            for item in plan.duplicates.prefix(20) { print("    \(item.slug)  (keeps \(item.originalSlug))") }
            if plan.duplicates.count > 20 { print("    and \(plan.duplicates.count - 20) more") }
            print("  \(plan.unmatchedPlaceholders.count) untouched placeholders with no real match (left alone)")
            for slug in plan.unmatchedPlaceholders.prefix(20) { print("    \(slug)") }
        }
        guard delete, let backup else {
            if !json, !plan.duplicates.isEmpty { print("Nothing was changed. Re-run with --delete --backup <file> to remove the duplicates.") }
            return
        }
        let file = URL(fileURLWithPath: (backup as NSString).expandingTildeInPath)
        let deleted = try await cleanup.apply(plan, backup: raw, to: file)
        print("Backed up \(raw.count) recipes to \(file.path) and deleted \(deleted) from Mealie. Run `recipes mealie` to update this library.")
    }
}
