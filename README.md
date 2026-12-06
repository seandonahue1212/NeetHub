# NeetHub

An iPhone app and Home Screen widget for NeetCode practice. The GitHub-style heatmap covers seven weeks on the small widget and 16 weeks on the medium widget. The app shows 30 days of activity and your streak. Tap any day in the app to see its problems. Built with SwiftUI and WidgetKit for iOS 17 or later.

<p>
  <img src="Screenshots/Connect.png" width="265" alt="One-time setup with Safari">
  <img src="Screenshots/History.png" width="265" alt="Optional import and widget setup">
  <img src="Screenshots/Activity.png" width="265" alt="Interactive calendar with selected problems">
</p>

The screenshots use sample data. NeetHub works offline with manual imports. Optional GitHub sync reads the default branch of a separate NeetCode solutions repository. No NeetHub account, backend or third-party packages are required.

## One-time setup

1. Choose **Connect NeetCode**. Open [NeetCode’s GitHub settings](https://neetcode.io/profile/github) in iPhone Safari and sign in if needed.
2. If you haven’t connected GitHub, connect it on NeetCode. Under **Commit Settings**, turn on **Auto-commit on submission** and select **Accepted Only**. This publishes new solution code to NeetCode’s public GitHub repository. Skip **Sync All Now**.
3. From that settings page, tap **Share → NeetHub**. Look under **More** if needed. Leave the sheet open while NeetHub checks your dates. Confirm the summary with **Finish setup** or **Import history**.
4. Touch and hold the Home Screen, tap **Edit → Add Widget** (or **+**), search for **NeetHub**, and choose a size.

One share covers the dates in NeetCode’s Daily Activity menu. You don’t need to type a GitHub username, create a token for a public repo or share individual submissions. New solves sync automatically while the integration stays enabled. Existing users can start from **Add past solves → Import all from NeetCode**.

### How the scan works

The Safari extension checks the standard repository link and the auto-commit filter. It opens Daily Activity in the same signed-in NeetCode page and reads each listed date, loading extra pages of dates and submissions as needed. It verifies the accepted count for each day, resolves the problem ID from the row’s history link and converts UTC times (minute precision) into local days. It keeps the earliest accepted time for each problem per day. Repeating a scan updates matching records and preserves other imports.

The scan relies on the website’s current layout. Keep Safari open. If a date fails or a count doesn’t match, nothing is saved. Reload and try again. If the site lists only today, check the summary before saving. Missing or deleted history cannot be reconstructed. GitHub bulk commits can group many submissions under one date, and NeetCode’s profile heatmap includes failed attempts.

### Other setup options

- **Start without GitHub** for private tracking. Choose **Import all from NeetCode** to share the Daily Activity page in Safari once. On-device tracking has no automatic source for future submissions. You can connect GitHub later.
- **Manual setup** accepts a username or repository URL. For a private repo, use a [fine-grained token](https://github.com/settings/personal-access-tokens/new) limited to that repository with **Contents → Read-only**. Confirm the filter and choose when it took effect.
- **Explore sample data** to try the calendar without an account. Sample data stays out of your history and widget.

## Add past solves

- **Individual results**. You can still share one accepted submission from its NeetCode history page in Safari.
- **Add by date**. Paste the problem link or its ID, choose the original calendar day and confirm NeetCode marked it Accepted. No time is required.
- **Import a list**. Paste comma- or tab-separated rows, or select a UTF-8 text file of up to 5,000 rows and 1 MB. Use simple unquoted fields. The third field must say `Accepted`. Rows with a missing or different verdict are skipped.

```csv
problem,date,status
binary-search,2025-08-14,Accepted
two-integer-sum,2025-08-15T20:12:00Z,Accepted
anagram-groups,08/17/2025 19:24,Accepted
```

Dates without a time keep their calendar day when you travel. ISO timestamps with a time zone represent an instant. Manually supplied month/day/year times use your iPhone’s current time zone. For lists you can deselect rows before saving. NeetHub skips future dates, invalid rows and repeated problem IDs on the same local day. Open **Imported solves** to see older entries beyond the widget window or swipe left to remove a mistake. Imports stay separate from the GitHub cache and never create commits.

## Try it in Simulator

1. Open **NeetHub.xcodeproj** in Xcode. Choose the **NeetHub** scheme and an iPhone simulator.
2. Run with **⌘R**. Tap **Explore sample data** to try the calendar without GitHub. Sample data stays in the app. The Home Screen widget displays your real history after setup.
3. For widget previews, open **Widget/NeetHubWidget.swift** in Xcode’s canvas.

## Install on your iPhone

1. In Xcode, sign in with your Apple developer account. Use a team that supports the App Groups capability.
2. Pick a unique reverse-DNS identifier. Change `BASE_BUNDLE_ID` in **Config.xcconfig**, or set it in an untracked **Local.xcconfig** beside that file. For example, use `BASE_BUNDLE_ID = com.yourname.neethub` with your own name.
3. In **Signing & Capabilities**, select the same team and automatic signing for **NeetHub**, **NeetHubWidget** and **NeetHubShare**. All three targets must have the same App Group, such as `group.com.yourname.neethub`. The project derives the group and extension ID from the base ID. If Xcode asks, register the group and make sure all three profiles include it.
4. Select your connected iPhone, enable Developer Mode if prompted, then run the NeetHub scheme.

## Refresh timing

Saving imports requests a widget reload. On-device tracking rolls over at local midnight without contacting GitHub. With GitHub connected, the following rules apply.

- Tap the widget’s heatmap to check GitHub in place. Once NeetCode has committed the solution, the widget can display it on the next successful check. Repeated taps within three seconds of a successful sync reuse that result.
- Open NeetHub to sync if the last result is at least 15 seconds old, or pull down to force a refresh.
- The widget requests a check after 15 minutes, or 5 minutes if it has seen a solve from the past hour. The first solve of a session needs to reach the device before the faster schedule kicks in. The calendar rolls over at local midnight.
- [WidgetKit](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date/) controls actual background timing. Requests can be delayed. More frequent checks use more battery, data and [GitHub API quota](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api). NeetHub has no push server.
- If an automatic check fails, the widget keeps the last successful result and requests a retry after 30 minutes. Tap the gear in NeetHub to replace an expired token or disconnect.

## How counting works

- Both widgets read down each column from Sunday to Saturday. The small widget shows six full weeks and the medium widget shows 15, plus the current week through today. Future cells are blank. The five shades represent 0, 1, 2, 3 or 4+ solves. In tinted mode, iOS supplies the color.
- The app uses Monday-first weeks and includes today plus the preceding 29 local calendar days.
- A commit such as `Add: binary-search - submission-2` counts once per problem per day, using its author timestamp in your current time zone. Solving the same problem on another day counts again.
- A streak can exceed 30 days. Yesterday’s streak remains active until the end of today.
- GitHub commit messages omit the verdict. Automatic setup verifies the **Accepted Only** setting and counts GitHub commits from the start of the scan. Manual setup uses your confirmed cutoff. Keep that filter enabled and reserve the repository for automatic accepted submissions. NeetHub cannot detect changes to NeetCode settings or independently verify each commit. If you switch to all attempts, turn off the confirmation in NeetHub and tap **Pause GitHub counting**. This hides GitHub activity while preserving confirmed imports.
- Bulk imports are ignored because one commit can represent many dates. Use **Add past solves** to restore the original dates.
- GitHub’s commits API is paginated. NeetHub fetches earlier windows when necessary to calculate the streak. A 50-request limit per sync protects against unusually large histories.

## Privacy

GitHub requests go directly from your device to the [commits API](https://docs.github.com/en/rest/commits/commits#list-commits). The app, widget and Share extension share a local cache of problem IDs, dates and repository settings. The Safari extension passes the standard repository name, scan time, date count, and accepted problem IDs and times to NeetHub. It never reads cookies, passwords, session tokens or solution code. The backfill never writes to GitHub. Private-repository tokens are stored in the shared device-only Keychain. **Disconnecting removes the local connection, token, cache and imported solves.** It leaves your GitHub repository unchanged. Revoke a token separately in GitHub settings.

## Development

For a hands-free first launch, set the Xcode scheme environment variable `NEETHUB_PUBLIC_REPOSITORY` to `owner/name` for one run. The app checks public access before saving. GitHub counting stays paused until confirmed in the app. For a repository known to sync accepted submissions only, you can also supply `NEETHUB_ACCEPTED_SINCE` with an ISO 8601 start time, including a time zone. This can confirm a matching, unconfirmed connection. Remove both variables after setup. Use the in-app form for private repositories.

Run `swift test` in this directory on macOS to test the shared Swift logic. Tests use local fixtures and require no GitHub account. Run `node --test ShareTests/History.test.cjs` for Safari extraction fixtures. To check the scan in an isolated WebKit world on macOS, run `swiftc -parse-as-library ShareTests/WebKitCheck.swift -o /tmp/NeetHubWebCheck && /tmp/NeetHubWebCheck` from the project directory. This test uses an offline page with fictional submissions. Use the NeetHub scheme’s Test action on a fresh iPhone simulator to exercise onboarding, import review and persistence. The UI test skips existing configurations and physical devices.

NeetHub is an independent project and is unaffiliated with NeetCode or GitHub.
