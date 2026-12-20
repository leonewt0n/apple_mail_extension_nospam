# Automatic Junk recovery for Apple Mail

Proposed for macOS. Awaiting approval. No mailbox changes during planning.

Move every existing and future message in each configured Junk or Spam mailbox to the same account’s Inbox. Include manually junked messages and genuine spam. Moves can sync to other devices. Pausing prevents future moves and leaves completed moves in place.

## Architecture

Build a Swift menu bar app using Mail’s Apple Events scripting interface. Apple’s [MailKit handler](https://developer.apple.com/documentation/mailkit/memessageactionhandler) runs during download. Its [actions](https://developer.apple.com/documentation/mailkit/memessageaction) lack a move to Inbox. The installed Mail scripting dictionary exposes move, mailbox account, top-level Junk and Inbox. Verify account-specific mapping before relying on it.

## Delivery and routing

| ID | Work and output | Owner | Depends on | Group |
|---|---|---|---|---|
| 1 | Prototype mailbox discovery and moves with disposable mail. Verify provider behavior and read status | Codex | Approval | A |
| 2 | Review account isolation, sync conflicts and recovery design | Gemini via agy | Approval | A |
| 3 | Implement Mail adapter, serial batch worker and tests | Codex | 1, 2 | B |
| 4 | Implement login startup, Automation onboarding, preview, pause and status | Codex | 3 | C |
| 5 | Verify end to end and document installation, limits and recovery | Director | 4 | D |

The critical dependency is proving that Mail can address both folders within each account. Use Grok for targeted debugging if the prototype fails. Keep mail data local.

## Behavior and acceptance

- Request Automation permission for Mail. Preview account mappings and counts before first activation. Require manual mapping for ambiguous folders. Never guess a destination or move across accounts.
- On enable, login and wake, scan synced mail. Repeat every 60 seconds while awake and logged in. Allow Mail to launch for automation and explain this during setup. Catch up after offline periods.
- Snapshot identifiers in bounded batches. Recheck source membership before moving. Preserve read state and flags. Verify destination after sync. Never delete, open attachments or change global spam settings.
- Retry transient failures with backoff. Detect repeated reclassification, suspend repeated moves for that message and show the exception. Record counts and errors without subjects, senders or bodies. Provide pause and instructions for manually returning messages to Junk while paused.
- Test two accounts with distinct messages, existing backlog, new arrivals, manual Junk moves, empty folders, large batches, interrupted runs, denied permission, offline sync, restart and wake. Confirm no duplicates, lost messages or changes to unrelated folders. Report unsupported providers explicitly.
