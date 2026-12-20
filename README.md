# SpamReturn

Swift menu bar utility for Apple Mail. This local build uses macOS JavaScript for Automation via osascript. No cloud service or email password is required.

1. Open SpamReturn and click **Connect Mail**. Allow SpamReturn to control Mail. If denied, review System Settings → Privacy & Security → Automation.
2. Check each Junk and Inbox pair. You can choose any folders, so verify the source carefully. Choose Skip account to exclude an account. Only one pair per account is supported.
3. Click **Preview** for a count. **Enable & move all** starts immediately and remembers selected pairs across launches. Select **Open at login** to start automatically after signing in.
4. Close the window to keep running. Use the tray with a downward arrow in the menu bar to reopen it. Pause stops after the current batch. To undo individual moves, pause and move messages back in Mail. Quitting keeps your enabled preference for the next launch.

Every selected message is eligible, including dangerous spam. Moves may sync across devices. The app does not open links or attachments or change junk filter settings. It can launch Mail. Your Mac must be awake and signed in.

Scans start on activation, launch and wake, and about 60 seconds after a successful scan. Each batch attempts up to 25 moves per account. Errors slow retries to at most 16 minutes apart. A move counts as verified only when Mail reports removal and a matching destination with unchanged read and flagged status. Sync delays or duplicate Message-IDs can cause verification errors even when messages moved. Check both folders before retrying. Held messages have had two attempts in an hour. Local preferences include mailbox mappings, counters and up to 5,000 recent message identifiers for detecting loops. No subjects or bodies are logged.

## Build and test

Run ./build.sh with Xcode installed. The output is build/SpamReturn.app, ad hoc signed by default. Rebuilding may require fresh Automation permission. Run the mock suite without accessing Mail with the command below.

    cat Sources/Mail.js Tests/Recovery.js | osascript -l JavaScript -

Live validation should use a disposable account with known read and flagged items. Check preview counts, destination and source after sync, then test new arrivals, wake and relaunch. Disable Open at login and quit before removing the app.

## Mail extension in version 1.1

Enable SpamReturn in Mail → Settings → Extensions. The sandboxed MailKit handler sends a local notification without message data when Mail downloads messages. The running companion can then check Junk sooner. Its periodic scans operate independently. To stop recovery, pause it in the menu bar. Disabling only the extension turns off the download notifications.
