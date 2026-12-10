# LeetBoard

An iPhone app and Home Screen widget for LeetCode and NeetCode practice. The GitHub-style heatmap covers seven weeks on the small widget and 16 weeks on the medium widget. The app shows 30 days of activity and your streak. Tap any day in the app to see its problems. Built with SwiftUI and WidgetKit for iOS 17 or later.

<p>
  <img src="Screenshots/Welcome.png" width="265" alt="LeetBoard welcome screen">
  <img src="Screenshots/LeetCode.png" width="265" alt="Connect a public LeetCode profile">
  <img src="Screenshots/Activity.png" width="265" alt="A shared calendar with accepted problems from both sites">
</p>

The screenshots use sample data. LeetBoard works offline with manual imports. Optional GitHub sync reads the default branch of a separate NeetCode solutions repository. No LeetBoard account, backend or third-party packages are required.

## One calendar, two sources

Each accepted problem counts once per site per local calendar day. Solving the same problem on both sites gives two contributions. Repeated submissions on the same site that day count once. Either site keeps the shared streak alive. The app shows which site each problem came from.

Upgrading from NeetHub keeps the existing app identifier, shared storage, Keychain service and widget kind. Your original history is attributed to NeetCode. The repository URL is unchanged.

## Connect LeetCode

1. Tap **Connect LeetCode** on the welcome screen or below the calendar. Enter your public username or a profile link like `https://leetcode.com/u/username/`.
2. LeetBoard fetches up to 20 recent accepted submissions directly from LeetCode. The app and widget keep previously seen solves and refresh the same profile. No password or GitHub connection is required.
3. For older dates, tap your connected profile and open [LeetCode Submissions](https://leetcode.com/submissions/) in iPhone Safari. Sign in to the matching account, tap **Share → LeetBoard**, then **Import history**. Keep the sheet open during the scan. You can repeat the import without double-counting.
4. To add NeetCode as well, open the gear for GitHub sync and **Add past solves** for older NeetCode history. To add the widget, touch and hold your Home Screen, choose **Edit → Add Widget** and search for **LeetBoard**.

The public feed is limited. If more submissions occur between checks than it returns, the widget may miss some activity. The signed-in import can recover results that LeetCode still lists. LeetBoard uses LeetCode’s website queries, which can change. It skips the public submission calendar because that calendar includes unsuccessful attempts.

## Connect NeetCode

1. Choose the way you sign in to NeetCode. Already using LeetBoard? Open **Add past solves** and choose your sign-in method.
2. For **GitHub**, sign in inside LeetBoard and keep the app open. For **Google**, follow the steps below.
3. For automatic widget updates, enable **Auto-commit on submission** and **Accepted Only** in [NeetCode’s GitHub settings](https://neetcode.io/profile/github). NeetCode publishes future solution code to a public GitHub repository. Skip **Sync All Now**. For automatic private tracking in Chrome on a Mac, use the extension below.
4. Touch and hold the Home Screen, tap **Edit → Add Widget** (or **+**), search for **LeetBoard**, and choose a size.

### Automatic NeetCode sync with a private repository

If you solve in Chrome, Edge or Brave on a Mac, the **LeetBoard Private Sync** extension reads your signed-in NeetCode Daily Activity page. It writes an accepted problem ID and its original UTC solve time to `.leetboard/accepted/` in your private repository. The existing iPhone app reads the dated commits. The extension never sends solution code.

1. Keep your existing Accepted Only start date in LeetBoard. Disable NeetCode’s native auto-commit, then make the submissions repository private in GitHub.
2. From a checkout of this project, run `./Chrome/build.sh`. Open your browser’s extensions page, turn on **Developer mode**, choose **Load unpacked**, and select `build/LeetBoardPrivateSync`. Keep this folder in place.
3. In the browser profile you use for NeetCode, sign in normally and click the extension’s toolbar icon. Enter the private repository name and a [fine-grained GitHub token](https://github.com/settings/personal-access-tokens/new) scoped to that repository with **Contents → Read and write**. Choose **Enable automatic sync**. It binds to the signed-in NeetCode profile. The token stays in extension storage on this Mac.
4. On iPhone, open **LeetBoard → gear → Private repository**, enter a separate token limited to the same repo with **Contents → Read-only**, and save. Your existing confirmed Accepted Only date applies to both native and extension commits.

Tracking starts on the UTC day you enable it. The extension checks on browser startup, after visiting or submitting on NeetCode, and about every five minutes while a NeetCode tab is open. It briefly opens its own background tab. If the Mac sleeps or Chrome is closed, it catches up on the next check. Keep the browser profile signed in. Click the extension to see its last check or retry an error. The widget follows its usual iOS refresh schedule. Older solves already in LeetBoard continue to count.

### Sign in with Google

[Google requires a supported browser](https://developers.google.com/identity/protocols/oauth2/policies). LeetBoard can use your existing Safari sign-in. You don’t need to enable a Safari web extension.

1. Tap **Google** or **Add past solves → Import with Google**, then **Open NeetCode in Safari**. If another browser opens, use Safari for this step. Sign in with Google only if prompted.
2. On NeetCode’s GitHub settings page, wait for the repository link and **Accepted Only**. Tap **Share → LeetBoard** once. Look under **More** if necessary. Leave the sheet open until it finishes, then return to LeetBoard. A complete multi-day import started in the app saves automatically. A scan with no accepted solves or only one listed date asks for review.
3. The widget checks GitHub going forward. You only need to backfill once.

**Already syncing and only want the GitHub dates?** Choose **Use an existing GitHub sync only** on first setup. Enter your public GitHub username and confirm when Accepted Only started. This requires no sign-in or share. It cannot recover solves from before sync or bulk commits. If the app is already connected, new accepted solves update automatically.

**Private history only** is available under **Other import options → Open Daily Activity**. Share that page once from Safari. GitHub sync remains off.

**Prefer to skip the Share sheet?** Under **Other import options**, enable **LeetBoard Import** for neetcode.io. LeetBoard detects an enabled extension on iOS 26.2 and later. Earlier versions have a manual start button. You can disable the extension after importing.

### How the scan works

LeetBoard reads each date listed in NeetCode’s Daily Activity menu, loading extra pages of dates and submissions as needed. It checks each day’s accepted count, resolves the problem ID from the row’s history link and converts UTC times (minute precision) into local days. It keeps the earliest accepted time for each problem per day. Repeating a scan updates matching records and preserves other imports.

The scan depends on the website’s layout. If a listed date fails or a count doesn’t match, nothing is saved. Try again after checking your connection. If the site lists only today, the summary says so. Missing or deleted history cannot be reconstructed. GitHub bulk commits can group many submissions under one date, and NeetCode’s profile heatmap includes failed attempts.

### Other setup options

- **Start offline** for private tracking. Choose **Import with Google** or **Import with GitHub** to sign in and import your history on this device. You can connect GitHub later for automatic updates.
- From the sign-in screen, open **More options → Manual setup** to enter a username or repository URL. For a private repo, use a [fine-grained token](https://github.com/settings/personal-access-tokens/new) limited to that repository with **Contents → Read-only**. Confirm the filter and choose when it took effect.
- **Explore sample data** to try the calendar without an account. Sample data stays out of your history and widget.

## Add past solves

- **Individual results**. You can still share one accepted submission from its NeetCode history page in Safari.
- **Add by date**. Paste a LeetCode or NeetCode problem link, choose the original calendar day and confirm it was accepted. Plain IDs are treated as NeetCode. No time is required.
- **Import a list**. Paste comma- or tab-separated rows, or select a UTF-8 text file of up to 5,000 rows and 1 MB. Use simple unquoted fields. The third field must say `Accepted`. Rows with a missing or different verdict are skipped.

```csv
problem,date,status
https://leetcode.com/problems/two-sum/,2025-08-14,Accepted
binary-search,2025-08-14,Accepted
two-integer-sum,2025-08-15T20:12:00Z,Accepted
anagram-groups,08/17/2025 19:24,Accepted
```

Dates without a time keep their calendar day when you travel. ISO timestamps with a time zone represent an instant. Manually supplied month/day/year times use your iPhone’s current time zone. For lists you can deselect rows before saving. LeetBoard skips future dates, invalid rows and repeated problem IDs on the same local day. Open **Imported solves** to see older entries beyond the widget window or swipe left to remove a mistake. Imports stay separate from the GitHub cache and never create commits.

## Try it in Simulator

1. Open **LeetBoard.xcodeproj** in Xcode. Choose the **LeetBoard** scheme and an iPhone simulator.
2. Run with **⌘R**. Tap **Explore sample data** to try the calendar without GitHub. Sample data stays in the app. The Home Screen widget displays your real history after setup.
3. For widget previews, open **Widget/LeetBoardWidget.swift** in Xcode’s canvas.

## Install on your iPhone

1. In Xcode, sign in with your Apple developer account. Use a team that supports the App Groups capability.
2. Pick a unique reverse-DNS identifier. Change `BASE_BUNDLE_ID` in **Config.xcconfig**, or set it in an untracked **Local.xcconfig** beside that file. For example, use `BASE_BUNDLE_ID = com.yourname.leetboard` with your own name.
3. In **Signing & Capabilities**, select the same team and automatic signing for **LeetBoard**, **LeetBoardWidget**, **LeetBoardShare** and **LeetBoardSafari**. All four targets must have the same App Group, such as `group.com.yourname.leetboard`. The project derives the group and extension ID from the base ID. If Xcode asks, register the group and make sure all four profiles include it.
4. Select your connected iPhone, enable Developer Mode if prompted, then run the LeetBoard scheme.

## Refresh timing

Saving imports requests a widget reload. On-device tracking rolls over at local midnight without contacting GitHub. With LeetCode or GitHub connected, the following rules apply.

- Tap the widget’s heatmap to check connected sources in place. Once the solution appears in the source feed, the widget can display it on the next successful check. Repeated taps within three seconds of a successful sync reuse that result.
- Open LeetBoard to sync if the last result is at least 15 seconds old, or pull down to force a refresh.
- The widget requests a check after 15 minutes, or 5 minutes if it has seen a solve from the past hour. The first solve of a session needs to reach the device before the faster schedule kicks in. The calendar rolls over at local midnight.
- [WidgetKit](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date/) controls actual background timing. Requests can be delayed. More frequent checks use more battery, data and [GitHub API quota](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api). LeetBoard has no push server.
- If an automatic check fails, the widget keeps the last successful result and requests a retry after 30 minutes. Tap the gear in LeetBoard to replace an expired token or disconnect.

## How counting works

- Both widgets read down each column from Sunday to Saturday. The small widget shows six full weeks and the medium widget shows 15, plus the current week through today. Future cells are blank. The five shades represent 0, 1, 2, 3 or 4+ solves. In tinted mode, iOS supplies the color.
- The app uses Monday-first weeks and includes today plus the preceding 29 local calendar days.
- A commit such as `Add: binary-search - submission-2` counts once per problem per day, using its author timestamp in your current time zone. Solving the same problem on another day counts again.
- A streak can exceed 30 days. Yesterday’s streak remains active until the end of today.
- GitHub commit messages omit the verdict. Automatic setup verifies the **Accepted Only** setting and counts GitHub commits from the start of the scan or an earlier confirmed cutoff for that same repository. Manual setup uses your confirmed cutoff. Keep that filter enabled and reserve the repository for automatic accepted submissions. LeetBoard cannot detect changes to NeetCode settings or independently verify each commit. If you switch to all attempts, turn off the confirmation in LeetBoard and tap **Pause GitHub counting**. This hides GitHub activity while preserving confirmed imports.
- Bulk imports are ignored because one commit can represent many dates. Use **Add past solves** to restore the original dates.
- GitHub’s commits API is paginated. LeetBoard fetches earlier windows when necessary to calculate the streak. A 50-request limit per sync protects against unusually large histories.

## Privacy

LeetCode profile queries send your public username directly to leetcode.com. A signed-in Safari share requests submission IDs, verdicts, problem slugs and times from that site. Only the matching username and accepted slugs and timestamps are passed to LeetBoard. No code or cookies are copied.

The in-app browser uses a temporary WebKit session. NeetCode and GitHub handle authentication. LeetBoard checks the NeetCode page for sign-in status, sync settings and accepted activity. The importer doesn’t read passwords, cookies, tokens or solution code. Closing the import screen ends the session.

The optional Safari web extension runs only on neetcode.io and www.neetcode.io. LeetBoard creates an import request that expires after 30 minutes. The web extension checks that request before examining activity and binds it to one Safari tab and profile. A Share sheet request is separate and only applies to the matching account and page type. Choosing LeetBoard directly in Safari without a matching request still shows a review before saving. After a successful save or cancellation, the request is removed. The extension sends accepted dates and problem IDs to its native component on this iPhone. It never requests access to Google’s sign-in site.

GitHub requests go directly from your device to the [commits API](https://docs.github.com/en/rest/commits/commits#list-commits). The app, widget and both extensions share a local cache of problem IDs, dates and repository settings. The Safari extension passes the standard repository name, scan time, date count, and accepted problem IDs and times to LeetBoard. It never reads cookies, passwords, session tokens or solution code. The backfill never writes to GitHub. Private-repository tokens are stored in the shared device-only Keychain. Disconnecting LeetCode removes its synced history while preserving manual imports and NeetCode data. Disconnecting GitHub keeps LeetCode and manual imports when LeetCode is connected. Otherwise it also removes the local imports, as the confirmation explains. It leaves your GitHub repository unchanged. Revoke a token separately in GitHub settings.

## Development

For a hands-free first launch, set the Xcode scheme environment variable `LEETBOARD_PUBLIC_REPOSITORY` to `owner/name` for one run. The app checks public access before saving. GitHub counting stays paused until confirmed in the app. For a repository known to sync accepted submissions only, you can also supply `LEETBOARD_ACCEPTED_SINCE` with an ISO 8601 start time, including a time zone. This can confirm a matching, unconfirmed connection. Remove both variables after setup. Use the in-app form for private repositories.

Run `swift test` in this directory on macOS to test the shared Swift logic. Tests use local fixtures and require no GitHub account. Run `node --test ShareTests/*.test.cjs` for the shared in-app and Safari extraction fixtures. To check the scan in an isolated WebKit world on macOS, run `swiftc -parse-as-library ShareTests/WebKitCheck.swift -o /tmp/LeetBoardWebCheck && /tmp/LeetBoardWebCheck` from the project directory. This test uses an offline page with fictional submissions. Use the LeetBoard scheme’s Test action on a fresh iPhone simulator to exercise onboarding, import review and persistence. The UI test skips existing configurations and physical devices.

LeetBoard is an independent project and is unaffiliated with LeetCode, NeetCode or GitHub.
