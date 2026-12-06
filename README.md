# Focus Desk

Focus Desk is a native SwiftUI macOS app for focusing on one long-running task at a time. It keeps the current task visible, tracks the next step, records what has been done, preserves per-task drafts locally, and keeps a lightweight journal of progress.

Supported release platform: **Apple Silicon, macOS 14 or later**. Intel builds are not supported. The current priority is a personal, locally installed application with signed GitHub updates. Public notarized distribution and the Mac App Store are later milestones.

## Screenshots

Day tracker in Focus Desk 0.5.0, using demonstration data.

**Light appearance**

![Day tracker in light appearance, with activity cards, timeline, tracking controls and daily balance](docs/screenshots/day-tracker-light.jpg)

**Dark appearance**

![Day tracker in dark appearance, with a running activity and recorded-time balance](docs/screenshots/day-tracker-dark.jpg)

## Highlights

- Native SwiftUI macOS application.
- SwiftData local persistence for tasks, progress entries, drafts, and completion state.
- Offline-first time architecture with a single replaceable server-time boundary.
- Keyboard-first workflow: previous, next, record-and-next, done, and dialog escape behavior.
- Task Manager window with Active and Completed tabs.
- Undoable completion toast with a five-second recovery window.
- WidgetKit source scaffold (not included in the distributed application yet).
- Dedicated Day tracker page under Focus with an adaptive activity palette: one-click switching, explicit pause, and editable names, colors, and icons. A compact palette is also available in the macOS menu bar.
- Drag activity cards to reorder the Day tracker palette, with a live animated preview. Dropping a card saves the order for future launches and the menu bar palette; dropping outside cancels the change.
- Activity appearance uses ten color swatches and quick icon choices. The More icons button opens a searchable, grouped catalog of 152 native symbols with recent selections.
- Day tracker includes calendar navigation, time totals, editable intervals, gap filling, splitting, and optional task links. Its selected date is shared with the Journal in Summary.
- Click a timeline row to select it; double-click to open its editor for time, activity and linked task. Additional actions remain available through the context menu.
- Start tracking opens a working session; Stop tracking closes it and any running activity. Activity timers can start only after Start tracking opens a session; clicking a card while tracking is stopped does nothing. Clicking the selected activity again pauses its timer and returns to Choose an Activity. Pausing an activity leaves the session open. Untracked counts only gaps inside sessions, in daily, weekly and monthly balances; old recorded history remains visible without inferred gaps. Sleep and app exit stop tracking; crash recovery ends at the last saved checkpoint. Sessions are included in backups.
- Timeline entries use compact, uniform rows. Edit an interval by double-clicking its row; row height does not depend on duration.
- Day tracker pairs a chronological activity journal with a native daily-balance ring and a color timeline. The layout stacks on narrow windows; category colors, archived history, and untracked gaps stay consistent across views.
- Balance switches between Day, Week, and Month, with category totals and recorded/untracked time for the selected calendar period. Weekly and monthly views include period navigation; current periods count only elapsed time. Week boundaries follow the system calendar, and the selected date remains shared with the daily timeline and Journal.
- Sidebar navigation: Focus (Desk, Day tracker), Manage (New Task, Tasks, Completed, Summary), and Tags.

## Desk views

In Focus Desk Personal and Dev, the workspace header switches between **Flow**, **Board** and **Map**. Use the project menu to narrow the workspace. Switching views keeps the selected task, and the app remembers the last view.

- **Flow** opens first in a new workspace. Use **+** on a project to add a task or create a **Section** for related tasks. On a Section, **+** adds a task directly to that Section. On a task, **+** creates a subtask. Enter the name and press Return to create it. Scroll horizontally in **All projects** or use the project menu to focus on one branch.
  Each task card shows the first unfinished next step, today's progress and a start/pause button. Adding a subtask preserves the parent's timer, daily goal and Journal. Each interval belongs to the task whose timer you started. Use the card menu to adjust the optional daily goal, enter manual time or set a total duration estimate. **Mark done** completes the task separately from its daily goal.
- **Board** groups open tasks into **In progress**, **Todo** and **In review**. Drag a card to change its status or its position. Add a card directly to a column. Existing tasks start in Todo. Completed tasks have their own collapsible section.
- **Map** shows the editable hierarchy of Desks, tasks, subtasks and next steps. Right-click a task and choose **Open task details…** to work with its notes and Journal. The **New task** dropdown also opens **Add journal entry** for the current task.

## Subtasks on Desk

The Task map opens on the current task at 100%. Scroll over the map to pan, including over a card. A two-finger scroll moves in both directions. Shift-scroll with a mouse wheel to pan horizontally. Scrolling outside the map moves the page. You can also drag the background to pan, pinch on a trackpad to zoom, or hold Command while scrolling to zoom around the pointer. Right-click empty space for **Fit map**, **Actual size**, zoom controls and the pan tool. Selecting a task or step highlights its incoming line. Branches start at the edge of their parent card. The Desk connects to its top-level tasks, and each task connects directly to its own subtasks and next steps. A running task’s line pulses while that task is selected. The lines flex as cards move. Reduce Motion keeps the selection visible with stationary lines.

In the personal or development app, right-click a task in **Task map** and choose **Add subtask…**. Subtasks and next steps start collapsed. Double-click a task to show its direct subtasks and individual next steps as connected nodes. Drag an expanded step to place it on the map. To move several steps together, Command-click or Shift-click their labels, or Shift-drag a selection rectangle from an empty spot with the hand tool off. Drag any selected label to move the group. Click empty space or press Escape to clear the selection. Its line follows it, and the map remembers its position relative to the task. Double-click the task again to collapse the branch. Each cloud on the map is called a Desk. Double-click its card to fold or unfold it. Drag its icon to move the whole Desk, or drag its name to move just the card. Hover over its name and click the circled plus to create a project inside that Desk. Right-click its name, icon or background and choose **Edit** to change the name, color and icon together. Click the icon beside the name to see more choices. **Save** applies your changes and **Cancel** discards them. To rename a Desk, task or step in place, click its label twice with a short pause. Press Return to save or Escape to cancel. The task details show the project and the path to the selected task. Click a parent in that path to open it.

You can also choose a parent in **New Task**, or select **Subtask** in **Voice note** before dictating. In **Update task**, the picker groups tasks by project and indents their children.

Right-click a Desk and choose **Delete**, or right-click a task or subtask and choose **Delete…**. Deleting a project removes its open and completed tasks, subtasks and journals together. Deleting a single task keeps its subtasks in the project. **Undo** restores the deletion in one action.

## Activity

To make one next step wait for another, expand both steps on the Task map. Drag the small circle on the step that must wait onto its prerequisite. The connector is on the left of a step in the wide layout and on top in the stacked layout. A lock in **Next step** shows which step is blocking completion. Moving the prerequisite to Journal unlocks the dependent step. Returning it to Next step restores the lock. Drag the circle again to replace the prerequisite, or right-click the dependent step and choose **Remove prerequisite**.

In Task map, click the sliders icon on a task to see today's time and its daily goal. Click the goal beside **Today** to choose **1 h**, **2 h**, **3 h** or **Custom** (5 minutes to 24 hours in five-minute steps). The default is one hour; **None** disables the goal while preserving recorded and manual time. The slider sets today's total in five-minute steps and adjusts the manual estimate above recorded timer time. The green fill and **Done today** use this task’s goal. Meeting the goal keeps the task open. Each new local day starts its own total with the same goal. Click elsewhere on the map to save and close the slider.

Activity records local start/end timestamps independently of tasks and journal entries. Selecting the active category again pauses its timer while leaving the working session open. Switching categories closes the previous interval and starts the next in one save. Category archival preserves historical intervals.

Sleep and normal application quit stop the working session and its running activity. While running, the application saves a checkpoint every 30 seconds. Following an unexpected exit, the unfinished interval is closed at that checkpoint; time while the app was unavailable is excluded from Untracked. Activity does not infer computer usage or pause when the mouse is idle. Day boundaries use the current local calendar, including daylight-saving transitions.

The existing tag chart remains an estimate from Journal entries; it is not combined with the measured Activity totals. Task links on activity intervals are optional and do not follow task navigation automatically.

Debug builds support `swift run FocusDesk --activity-preview` for Day tracker checks and `swift run FocusDesk --flow-preview` for four projects and twenty Russian-language tasks in Flow. Add `--flow-preview-dark` for dark appearance or `--flow-preview-compact` for a 920×620 window (otherwise 1248×680). Flow preview uses an in-memory store and separate preferences; it does not modify the working database. Release builds ignore preview options.

## Build

For a complete macOS application bundle, use Xcode 16 or newer on an Apple Silicon Mac:

```sh
python3 scripts/release.py local
```

The app is created at `dist/DerivedData/Build/Products/Debug/Focus Desk.app`. It is called **Focus Desk Dev** when running and uses a separate, sandboxed development workspace. No Apple Developer membership is required for this ad-hoc signed local build. It is not a public release.

In Focus Desk Personal (0.6.0+) or Focus Desk Dev, open **Desk → microphone → Connect OpenAI** and enter your personal OpenAI API key. You can keep it in memory for this session or save it in macOS Keychain. Choose **New task** or **Update task**, then **Record → Stop recording → Transcribe**. You can also type or paste a note. **Create draft** prepares an editable title, description and next steps. Review the project and optional parent for each draft. Choose a project from the folder menu or enter a new name. A named subtask becomes its own task with independent completion. You can also dictate a project on its own or choose **Create project…** from the widget’s **…** menu. Add any GPT suggestions you want, then save each draft. When updating a task, the app sends its title, description and next steps along with the note. Audio is sent to OpenAI when you select **Transcribe**. OpenAI API usage is billed to your API account.

In **Focus Desk → Settings…** (⌘,), use **OpenAI → Task instructions** to set drafting preferences in plain text or Markdown. Changes save automatically on this Mac. **Create draft** includes these rules for new tasks and updates. Clear the field to restore the default behavior.

`FocusDesk.xcodeproj` includes shared schemes for development, personal use, Developer ID distribution on GitHub, and Mac App Store distribution. All build **arm64 only** with macOS 14 as the minimum. Version and build number live in `Config/Version.xcconfig`.

For daily personal use, build `python3 scripts/release.py personal`. This sandboxed app includes **Focus Desk > Check for Updates...**, powered by Sparkle 2.10.0. After an update is published, this command checks, downloads, installs and relaunches with the user's confirmation. Metadata and archives require Ed25519 signatures, and installation requires saving data and creating a recovery copy. It does not download or install updates in the background. The first personal installation must be built locally; its ad-hoc signature is **not** Apple Developer ID signing or notarization. See [personal updates](docs/personal-updates.md) for installation and publishing.

The dependency-free Swift package remains the test and lightweight development entry point:

```sh
swift build
swift test
swift build -c release --arch arm64
swift run FocusDesk
```

These Swift package commands do not create a distributable app bundle and are not sandboxed. Use the Xcode build to test distribution behavior. Before moving real data from an old Swift package build to the new sandboxed app, export a backup and restore it in the new app. Nothing is automatically moved or deleted.

The widget scaffold is disabled in the app until a real extension, App Group and signing configuration are added. The extension entry point uses `FOCUS_DESK_WIDGET_EXTENSION`; the app writer separately uses `FOCUS_DESK_WIDGET_HOST`. Do not enable either in a release without updating entitlements and the privacy manifest.

Debug Swift package builds can use `FOCUS_DESK_SERVER_TIME_URL` with an HTTP `Date` endpoint. Release builds always use the local clock. The personal and development apps use outgoing networking for voice notes. Each keeps its own OpenAI key and task instructions. Updater builds use it for GitHub downloads. Cloud sign-in remains an unfinished UI. The App Store target does not link Sparkle or include its update settings.

Packaging, signing, notarization, Apple account setup, and release gates: [macOS release guide](docs/macos-release.md).

## Data Protection

Open **Focus Desk > Data & Backups...** in the macOS menu bar to export, restore, or create a local backup.

- Save failures are shown in the app. Bound text remains available for retry; failed Journal submissions retain the original draft and do not create duplicate entries. New Task and Task Manager editor forms only close or clear after a successful save.
- Tasks and Journal entries have undoable deletion. The last 20 deletions can be undone during the current session using the banner or **Focus Desk > Undo Last Deletion**. A successful recovery copy is required before deleting tasks, Journal entries, or Day tracker intervals.
- Automatic backups coalesce changes over up to 30 seconds and flush on a normal quit. The latest snapshot in each local hour is kept, retaining 48 hourly files. The last 20 pre-deletion, pre-restore, or manually created recovery copies are retained separately.
- Versioned JSON backups contain all tasks, completed state, Markdown, tags, drafts, Journal, activity categories (including archived ones), intervals, and task links. UI preferences and account settings are not included. Imports are limited to 64 MB and validated before changing the workspace.
- Restore replaces the workspace, saves a recovery copy first, and refreshes both data contexts. Imported active activity ends at its saved checkpoint; time away is not counted.
- Startup creates a consistent SQLite snapshot before opening/migrating a production database. It includes committed WAL data. The last five successful-start snapshots are retained; failed opens do not prune them. An unreadable database shows a recovery screen instead of being silently reset. Recovering a JSON backup creates a separate database and preserves the original files.
- Backups are stored under Application Support in `FocusDesk/Backups` (inside the app container for sandboxed distribution). They are **not encrypted** and remain on this Mac. Export copies to another protected location for device-loss protection. Local copies are not cloud sync.

Implementation and release checks: [Data protection](docs/data-protection.md).
