import Foundation

public protocol Action {
    var id: String { get }
    var risk: RiskLevel { get }
    var reversible: Bool { get }

    /// Read-only: describes what apply WOULD do. Touches nothing.
    func preview(_ ctx: Context) throws -> PreviewResult

    /// Performs the change. MUST back up anything it mutates via `backup`
    /// and return a RevertPlan describing how to undo it.
    func apply(_ ctx: Context, backup: BackupStore) throws -> ActionOutcome
}
