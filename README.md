# NeetHub

An iPhone app and Home Screen widget for NeetCode practice. The GitHub-style heatmap covers seven weeks on the small widget and 16 weeks on the medium widget. The app shows 30 days of activity and your streak. Tap any day in the app to see its problems. Built with SwiftUI and WidgetKit for iOS 17 or later.

<p>
  <img src="Screenshots/Welcome.png" width="265" alt="NeetHub welcome screen and medium widget preview">
  <img src="Screenshots/Activity.png" width="265" alt="Interactive calendar with selected problems">
</p>

Both screenshots show the built-in sample data. NeetHub reads the default branch of a separate NeetCode solutions repository. It needs no backend or third-party packages.

## Try it in Simulator

1. Open **NeetHub.xcodeproj** in Xcode. Choose the **NeetHub** scheme and an iPhone simulator.
2. Run with **⌘R**. Tap **Explore sample data** to try the calendar without GitHub. Sample data stays in the app. The Home Screen widget displays real data once you connect.
3. For widget previews, open **Widget/NeetHubWidget.swift** in Xcode’s canvas.

## Install on your iPhone

1. In Xcode, sign in with your Apple developer account. Use a team that supports the App Groups capability.
2. Pick a unique reverse-DNS identifier. Change `BASE_BUNDLE_ID` in **Config.xcconfig**, or set it in an untracked **Local.xcconfig** beside that file. For example, use `BASE_BUNDLE_ID = com.yourname.neethub` with your own name.
3. In **Signing & Capabilities**, select the same team and automatic signing for **NeetHub** and **NeetHubWidget**. Both targets must have the same App Group, such as `group.com.yourname.neethub`. The project derives the group and extension ID from the base ID. If Xcode asks, register the group and make sure both profiles include it.
4. Select your connected iPhone, enable Developer Mode if prompted, then run the NeetHub scheme.

## Connect NeetCode

1. In [NeetCode’s GitHub settings](https://neetcode.io/profile/github), enable auto-commit with **Accepted only**. Choose a dedicated solutions repository. This source-code repository is separate from that one.
2. In NeetHub tap **Connect GitHub repository**. Enter the solutions repository as `owner/name` or paste its GitHub URL.
3. For a public repository, leave the token blank. For a private repository, create a [fine-grained personal access token](https://github.com/settings/personal-access-tokens/new) for only that repository. Grant **Contents → Read-only**. Paste it into the app and tap **Connect and sync**. Never put a token in the project.
4. Long-press the Home Screen, tap **Edit → Add Widget** (or **+**), search for **NeetHub**, choose a size and tap **Add Widget**.

## Refresh timing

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
- Commit messages omit the verdict. If you sync all attempts, wrong answers can count too. Manually synced submissions can appear on their sync date. Changing the filter won’t correct older commits.
- Bulk imports are ignored because one commit can represent many dates. If you only have a bulk import, the calendar starts empty. Submit an accepted solution with auto-commit enabled to see the first tile.
- GitHub’s commits API is paginated. NeetHub fetches earlier windows when necessary to calculate the streak. A 50-request limit per sync protects against unusually large histories.

## Privacy

GitHub requests go directly from your device to the [commits API](https://docs.github.com/en/rest/commits/commits#list-commits). The app and widget share a local cache of problem IDs, dates and repository settings. Private-repository tokens are stored in the shared device-only Keychain. Disconnecting removes the local connection, token and cache. It leaves your GitHub repository unchanged. Revoke a token separately in GitHub settings.

## Development

For a hands-free first launch, set the Xcode scheme environment variable `NEETHUB_PUBLIC_REPOSITORY` to `owner/name` for one run. The app checks public access before saving and leaves existing connections alone. Remove the variable after setup. Use the in-app form for private repositories.

Run `swift test` in this directory on macOS to test the shared Swift logic. Tests use local fixtures and require no GitHub account. The Swift package covers the core only. Use the Xcode project for the app and widget.

NeetHub is an independent project and is unaffiliated with NeetCode or GitHub.
