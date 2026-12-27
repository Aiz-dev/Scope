# Scope | Architecture and design

## Product direction
Scope is a development-only workspace. School and day-to-day scheduling are outside its scope. It distinguishes learning by the human from development delegated to an AI agent.

- **Learn:** understanding, code reading, independent implementation, technical judgment.
- **Practice:** a concrete next task, not a fixed quota. Unfinished work retains its identity and moves to the next eligible day; completed work is preserved.
- **Build:** project plans, completion criteria, user decisions, verification and report history.
- **Memo:** fast, unconstrained capture; categories and links are optional.
- **Report import:** preserve original text, extract candidates locally, require user confirmation; uncertain results stay unconfirmed.

## Layers
- `App/`: SwiftUI presentation, platform navigation, authentication, study and task views, motion.
- `Sources/PostCore/`: storage, report/learning models, daily progress, management, recovery, sync.
- `Tests/PostCoreTests/`: core and regression tests.
- `DevPost.xcodeproj/`: shared Xcode project.
- `Scripts/`: development smoke checks.

Data remains on each device. Manual LAN sync has authenticated encryption; only the defined shared fields are synchronized. Original report text, drafts and local settings are not assumed to be shared. Keychain authentication is device-specific. Deleting a learning record must recalculate the derived state rather than erase the curriculum.

## Design
Dark graphite, subdued blue, thin typography, minimal dividers, mobile readability. The matte folded S-shaped FOLD icon is distinct from the developer's mark. The opening motion folds the shape (1.0 s), guides a soft light over it (0.4 s), holds (0.2 s), and fades (0.4 s). It supports skipping and Reduce Motion and does not replay when merely re-locking.

## Learning flow
Systematic learning → independent practice → review/progress recording. A usual session is 30/40/20 minutes, adjustable to circumstances. The curriculum, completed evidence, and next action are separate; AI-generated test results do not imply human mastery.

## Development process
Human decides intent and acceptance. An orchestrator coordinates Architect (design), Developer (implementation), and independent Verifier (testing and reporting). Failed checks return to implementation; evidence and unverified items remain distinct.
