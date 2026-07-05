import Foundation

/// Thrown by an `Action` that failed partway through after already making
/// (and backing up) some changes. `completed` carries the restore mappings
/// for the changes it DID make, so the orchestrator can still journal them
/// and keep them undoable. `underlying` is the original failure.
public enum ActionExecutionError: Error {
    case partial(actionID: String, completed: [RestoreMapping], underlying: Error)
}
