# Pithead

A macOS menu bar app for [Mailpit](https://mailpit.axllent.org). A pithead is the building at the top of a mine shaft, where whatever comes up from the pit arrives.

- Shows the unread count and the latest messages, and updates as soon as mail arrives.
- Finds sign-in codes and confirmation links, and copies them in one click, from the list or the notification.
- Opens a message in Mailpit when you click it.

Needs macOS 14 or later. There are no dependencies.

## Install

Needs [just](https://just.systems) and Apple's Command Line Tools (`xcode-select --install`).

```sh
just install
```

Then open Settings from the button at the bottom right of the panel and enter your Mailpit address. **Web address** is only for when messages should open somewhere else, such as behind a reverse proxy.

The build is signed for your Mac only. After a rebuild, macOS may ask again for access to notifications, your local network and the saved password.

## Good to know

- Pithead never deletes mail. It changes read status only when you use **Mark all read**, or when you copy if you turn that setting on. Opening a message in Mailpit marks it as read, as usual.
- Codes and links are guesses. Hover over **Copy link** to see the full link before you use it.
- The password is stored in the Keychain. Over plain `http://` it crosses the network unencrypted.

## Develop

```sh
just test
just build
build/Pithead.app/Contents/MacOS/Pithead -server http://localhost:8025   # try another server without saving it
```

`Sources/PitheadCore` has the Mailpit client, the mail parser and the code finder. `Sources/Pithead` is the app.
