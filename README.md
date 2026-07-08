# Webex Presence Menu Bar

A native macOS menu bar application for monitoring a Webex user's presence status.

## Features

- Runs from the macOS menu bar.
- Lets you enter the Personal Access Token in the menu bar interface.
- Lets you enter a target user's email address.
- Lets you choose which Webex presence statuses should trigger an alert.
- Lets you configure the polling interval in seconds.
- Polls the Webex People API for presence information.
- Displays a temporary macOS Notification Center banner with sound when the target changes into a selected status.

## Monitored Status Values

- `active`
- `call`
- `DoNotDisturb`
- `inactive`
- `meeting`
- `OutOfOffice`
- `pending`
- `presenting`
- `unknown`

## Personal Access Token

Paste a [Personal Access Token](https://developer.webex.com/docs/getting-your-personal-access-token) into the **Personal Access Token** field in the menu bar app. The token is kept in memory while the app is running and is not written to disk.

You can optionally prefill the token from the environment before launching the app:

```bash
export WEBEX_ACCESS_TOKEN="<your-token>"
swift run WebexPresenceMenuBar
```

The token must be authorized for the Webex People API endpoint used by this app. If `WEBEX_ACCESS_TOKEN` is set, the app loads it into the token field and still lets you replace it in the interface.

## API Endpoint

The app queries Webex by email using:

```text
GET https://webexapis.com/v1/people?email=<email>
```

The response includes the user's `displayName`, `emails`, and `status` fields. See the Webex API documentation:

https://developer.webex.com/messaging/docs/api/v1/people/get-person-details

## Build

```bash
swift build
```

## Run

```bash
swift run WebexPresenceMenuBar
```

## Install as a macOS Application

To build and install the unsigned `.app` bundle for only the current user, run:

```bash
chmod +x Scripts/install-app.sh
Scripts/install-app.sh --user
```

This installs the app to:

```text
~/Applications/Webex Presence Menu Bar.app
```

To install system-wide into `/Applications`, run:

```bash
chmod +x Scripts/install-app.sh
Scripts/install-app.sh
```

The system-wide install may prompt for `sudo` if your user cannot write to `/Applications`.

Because the app is unsigned, macOS may require you to allow it in **System Settings > Privacy & Security** the first time you open it.

## Notes

- The app alerts only when the observed status changes into one of the selected statuses.
- The minimum polling interval is 1 second.
