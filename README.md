<img src="docs/icon.png" width="96" alt="">

# Pithead

A macOS menu bar app for [Mailpit](https://mailpit.axllent.org), the email testing tool. A pithead is the building at the top of a mine shaft, where whatever comes up from the pit arrives.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/panel-dark.png">
  <img src="docs/panel-light.png" width="424" alt="The panel: seven messages with their sender, inbox and time. Two have a button with a sign-in code, and one has a button to copy a link.">
</picture>

- Shows the unread count and the latest messages, and updates as soon as mail arrives.
- Finds sign-in codes and confirmation links, and copies them in one click, from the list or from the notification.
- Opens a message in Mailpit when you click it.
- Reconnects by itself after your Mac sleeps, changes network or loses the server.

## Install

You need macOS 14 or later, and a running Mailpit.

1. Download the `.dmg` from the [latest release](https://github.com/umayr/pithead/releases/latest), open it and drag Pithead to Applications.
2. Open Pithead. macOS refuses the first time, because the app isn't notarized by Apple.
3. Go to **System Settings → Privacy & Security**, scroll down to the message about Pithead and click **Open Anyway**.

macOS may then ask to let Pithead show notifications and find devices on your local network. It needs the second one if Mailpit runs on another machine at home or at work.

To build it yourself instead, which avoids steps 2 and 3, you need only Apple's Command Line Tools (`xcode-select --install`):

```sh
git clone https://github.com/umayr/pithead.git
cd pithead
make install
```

## Settings

Click the button at the bottom right of the panel, then **Settings…**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/settings-dark.png">
  <img src="docs/settings-light.png" width="512" alt="The settings: the server's address and username, notifications, and what the menu bar shows.">
</picture>

- **Address** is where Pithead reaches Mailpit's API. It starts as `http://localhost:8025`.
- **Web address** is where messages open in your browser, if that's different, such as behind a reverse proxy.
- **Username** is for a Mailpit that [asks for a login](https://mailpit.axllent.org/docs/configuration/http/). The password is kept in your Keychain.
- **Only these inboxes** limits notifications to some tags or recipients, such as `shop, ops`. An inbox is a message's first tag, or the name before the @ if it has none.

## Good to know

- Pithead never deletes mail. It marks mail as read only when you click **Mark all read**, or when you copy if you turn that on. Opening a message in Mailpit marks it as read, as usual.
- Codes and links are guesses, and anyone who can send mail to your Mailpit can put a link in it. Hover over **Copy link** to see where it goes.
- Over plain `http://`, your password and mail cross the network unencrypted.
- Pithead talks only to the server in its settings. It has no analytics and doesn't check for updates.

## Develop

```sh
make          # list the targets
make check    # what CI runs: lint and test
make build    # build build/Pithead.app
```

Some tests run against a real Mailpit, which they start and stop themselves. They are skipped unless you say where it is:

```sh
make test MAILPIT="$(which mailpit)"
```

To try a build with another server, without saving it in the settings:

```sh
build/Pithead.app/Contents/MacOS/Pithead -server http://localhost:8025
```

`Sources/PitheadCore` has the Mailpit client, the mail parser and the code finder. `Sources/Pithead` is the app. There are no dependencies.

To release, push a tag such as `v1.2.3`. Once CI passes on it, GitHub Actions publishes a release with the disk image, for Apple silicon and Intel.

## License

[MIT](LICENSE)
