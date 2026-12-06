# Data protection

## Ownership

`TaskStore` is the main-actor boundary for task creation, completion, Journal submission, deletion, undo, and saving bound edits. Its main context has autosave disabled so success and failure are explicit. It saves pending edits before a destructive operation; failures roll back only the new operation. Relationship inserts are detached before rollback, and live values are restored for models retained by SwiftUI.

`ActivityStore` keeps a separate context. Successful commits and checkpoints schedule backups. `WorkspaceSession` coordinates restoration and refreshes the activity context and all workspace windows afterward. Do not add view-level `try? save()` calls or introduce another unsupervised writer.

`BackupStore` reads committed records through a fresh context, not a cached view query. Export additionally includes pending task text from the main context, allowing text rescue when database writes fail. Local automatic writes use atomic replacement and restrictive file permissions. The exported JSON format is versioned independently of the database schema. Format 4 includes each nested project's Desk. Formats 1–3 remain importable. Format 3 includes named projects and parent task IDs. Format 2 includes tracking sessions and checkpoints. Format 1 restores without inferred sessions. Restore and startup close unfinished sessions at their saved checkpoints.

## Schema changes

The existing two-model task database is represented by schema 1; the four-model activity database is schema 2. Schema 3 adds tracking sessions. Schema 4 adds projects and optional project and parent fields on tasks. Schemas 1 through 3 use frozen definitions in `HistoricalModels.swift`. Tasks without an explicit project retain their original Desk grouping by tag. Both previously unversioned databases are tested against the migration plan. Entity names, relationship identity, and the legacy sort-order attribute mapping are preserved.

Before the next structural model change, freeze the existing schema's model definitions and introduce a new version and migration stage. Do not modify historical schema definitions in place. Include a disk-based fixture migration test that checks every stored field and relationship, not just record counts.

Schema 5 adds an optional parent Desk key to projects. Schema 4 retains its frozen project model. Existing projects open as top-level Desks, and tasks grouped by a legacy tag keep their original membership. The empty parent key denotes the Untagged Desk. A project without a parent key represents a top-level Desk.

Schema 6 adds daily manual time estimates keyed by task ID and local calendar date. Each estimate has a duration only. Day tracker continues to use recorded intervals and sessions. Backup format 5 preserves the estimates, including historical task IDs. Restoring formats 1–4 starts with an empty set of estimates.

Schema 7 adds optional stable next step IDs and prerequisite links to tasks. Schemas 4–6 keep their original task and Journal models. Existing checklists acquire IDs when their first dependency is set. Backup format 6 includes the IDs, dependency edges and the Journal entry corresponding to each completed step. Earlier backups restore with independent steps. Deleting a prerequisite releases dependent steps. Undoing the task deletion or returning the prerequisite from Journal restores the link through its original ID.

Schema 8 adds an optional daily goal in minutes to each task. Schema 7 retains its original task and Journal definitions. Existing tasks use a one-hour goal until edited. Backup format 7 preserves per-task goals and whole-minute manual estimates up to 24 hours. The slider selects five-minute totals and stores the difference above recorded timer minutes. Changing a goal preserves existing estimates and recorded intervals. Formats 5 and 6 retain their original estimate validation.

Schema 9 adds an optional Board column and position to each task. Schema 8 retains its original task and Journal definitions. Existing open tasks appear in Todo in their previous task order. Board moves preserve the task's original order in other views, its completion date and its timer history. Completed tasks keep their column for reopening. Backup format 8 includes Board columns and positions. Imports from versions 1–7 use the same defaults as migrated tasks.

Schema 10 adds an optional prerequisite ID to a task. Backup format 9 carries it through export, restore and undo. The earlier Flow implementation converted open checklist items into child tasks in a single save after writing a recovery copy. The current Flow displays next steps inline and performs no conversion on opening; existing promoted subtasks retain their ownership and history. The explicit TaskStore conversion operation remains supported. Existing step IDs carry their prerequisite links into the task tree. Checked Markdown rows, archived links, Journal entries and historical activity keep their owners. Reopening Flow skips rows already converted.

Schema 11 adds an optional total estimate in minutes to a task. Backup format 10 includes this field. Earlier stores and backups open with the estimate unset. Progress uses the task’s recorded intervals across all days. Updating the estimate preserves the daily goal and activity history.

Backup format 11 adds an explicit no-goal choice without changing the database schema: `dailyGoalMinutes = 0` disables the daily target; `nil` retains the legacy one-hour default. Time continues to accumulate with no target, and restoring an older backup keeps its original goal behavior. Formats 7–10 still reject zero goals. Changing or disabling a goal preserves recorded intervals, manual estimates, Journal and task completion state.

SQLite startup snapshots use the public SQLite online-backup API. Copying just the `.store` file from an open WAL database is not an acceptable backup. The JSON format is the user-facing recovery path; raw `.store` snapshots are a support fallback and must not be copied over a running database.

## Restore contract

1. Decode and validate the entire backup before mutation. Reject unsupported versions, duplicate IDs, missing projects, dangling or circular parent tasks, dangling Journal/category relationships, invalid intervals, and overlaps. Historical task references on activity may intentionally point to a deleted task.
2. Require explicit confirmation of replacement and show record counts.
3. Save pending task changes and write a recovery copy. Abort if either fails.
4. Upsert matching IDs, remove missing records, and save all changes once. Restore cached values and roll back if the save fails.
5. Refresh activity state, recreate workspace view state, clear obsolete undo history, and checkpoint automatic backup state. Restored running intervals are closed at their saved checkpoint.

If startup cannot open the database, JSON recovery writes a new `recovered-<UUID>.store`. An atomically written `active-store.json` selects that database only after a successful save. The old database and its sidecars are never overwritten or deleted by this path. A missing or invalid marker target is an error, not permission to create an empty workspace.

## Limits

- Local files are not encrypted by Focus Desk. FileVault and encrypted external backup storage remain separate user/system choices. No backup content is sent to a server.
- Retention is bounded: 48 hourly snapshots, 20 recovery copies, five startup database snapshots. Export important milestones separately.
- Automatic backups may lag the latest committed data by up to 30 seconds. Uncommitted form text is not a crash-proof draft system. A sudden power loss or a failed disk can still destroy changes that could not be written anywhere.
- Undo history is session-local. Persistent recovery after relaunch uses backup restoration, which replaces the entire workspace rather than merging individual records.
- Import/export currently supports workspaces up to 64 MB. Larger workspaces need a streaming format before increasing this limit.

## Release gates

- Apple Silicon only; build release artifacts with `--arch arm64`. No Intel or universal-binary QA promise.
- Run the automated migration, save-failure, round-trip, undo, WAL snapshot, retention, and recovery tests on the oldest supported macOS as well as the current release before publishing.
- Verify export/import and startup recovery in the signed sandboxed app with the user-selected read/write file entitlement. This Swift package does not yet contain the final App Store project, signing configuration, or installer.
- Verify a normal quit, forced quit, disk-full condition, read-only backup destination, and an app upgrade using disposable data. Never run destructive recovery tests against a user's production database.
- For Mac App Store vs. GitHub builds, explicitly test the transition between sandbox and non-sandbox storage. Do not silently move or replace one installation's database.

## API references

- [SwiftData model contexts](https://developer.apple.com/documentation/swiftdata/modelcontext)
- [Schema migration plans](https://developer.apple.com/documentation/swiftdata/schemamigrationplan)
- [Accessing files from the macOS App Sandbox](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)
- [SQLite online backup](https://www.sqlite.org/backup.html)
