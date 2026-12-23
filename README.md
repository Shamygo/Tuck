<p align="center"><img src="Icon/preview.png" width="160" alt="Tuck icon"></p>
<h1 align="center">Tuck</h1>
<p align="center">Click the red button and an app disappears, Dock icon and all, but keeps running.<br>Bring it back from the menu bar whenever you want.</p>
<p align="center"><a href="https://github.com/Shamygo/Tuck/releases/latest/download/Tuck.dmg"><b>Download Tuck for Mac</b></a></p>
<p align="center">Free and open source. macOS 14 or later, Apple silicon and Intel.</p>

<p align="center"><img src="docs/settings.png" width="520" alt="Tuck's settings window, with a list of apps and a No Dock icon checkbox for each"></p>

## Install

### Option 1: Download

1. [Download Tuck.dmg](https://github.com/Shamygo/Tuck/releases/latest/download/Tuck.dmg), open it, and drag **Tuck** into **Applications**.
2. Open Tuck. **macOS will block it the first time**, because Tuck isn't registered with Apple (that requires a paid developer account). Close the message.
3. Go to **System Settings > Privacy & Security**, scroll down, and click **Open Anyway** next to the message about Tuck.

### Option 2: One command

Open **Terminal**, paste this, and press Return. It downloads the same app, checks that it arrived intact, and opens it. macOS doesn't show the warning this way.

```bash
curl -fsSL https://raw.githubusercontent.com/Shamygo/Tuck/main/install.sh | bash
```

You can [read the script](install.sh) first. Run it again any time to update.

### Then: allow Accessibility access

Tuck needs this to notice clicks on red buttons and to hide windows.

1. Go to **System Settings > Privacy & Security > Accessibility**.
2. Turn on **Tuck**. If it isn't listed, click **+** and choose it from Applications.

Tuck's menu bar icon changes from a warning triangle to a tray when it's ready.

## Use it

1. Click the tray icon in the menu bar and choose **Settings…**.
2. Click **Add App** and pick an app. If it's already open, let Tuck relaunch it.
3. Click that app's red button. It disappears, and the tray icon shows how many apps are hidden.
4. To bring it back, click the tray icon and choose the app.

Turn on **Open Tuck at login** in Settings so it's always running.

| To do this | Do this |
| --- | --- |
| Really close a window | Hold Option and click the red button |
| Quit a hidden app | Open Tuck's menu, hold Option, and click the app |
| Force quit a hidden app | Tuck's menu > **Force Quit** (ends background parts too, and unsaved work is lost) |
| Keep an app's Dock icon, and only hide its windows | Untick **No Dock icon** in Settings |

## Good to know

- **Apps you add have no Dock icon the whole time they're running**, not only while hidden. macOS only lets an icon be left off when an app starts, so Tuck quickly quits and reopens apps that start normally. If you opened one with a file or link, open that again.
- While an app has no Dock icon, it also has no menus at the top of the screen and isn't in Command-Tab.
- The red button hides all of an app's windows, not just one.
- Hiding an app isn't quitting it. Remote access apps such as AnyDesk stay reachable while hidden, so quit them from Tuck's menu when you're done.
- Tuck never changes other apps' files.
- Tuck relies on an undocumented macOS feature to remove Dock icons, so a future macOS update could break that part.
- Tuck has only been tested on macOS 27.3 with Apple silicon. If you try it on something else, [tell us how it goes](https://github.com/Shamygo/Tuck/issues).

## Fix a problem

**The red button closes the app as usual.** Check that Tuck is running and turned on in Accessibility. If you just updated Tuck, select it in the Accessibility list, click **-**, then add it again.

**The Dock icon is still there.** If the app is pinned, right-click its icon and choose **Options > Remove from Dock**. Otherwise, open Tuck's menu and choose **Relaunch … Without Dock Icon**. Some apps, such as Gemini, always turn their own icon back on. Tuck stops trying after two attempts, and only hides their windows. To make it try again, turn **No Dock icon** off and on in Settings. Others, such as Claude, sometimes turn it back on while they're running. Tuck can still hide them, and relaunching removes the icon again.

**An app closes and doesn't come back when I open it.** Update to the latest version of Tuck. Earlier versions did this with apps that keep a helper running in the background, such as AnyDesk.

**I can't see Tuck in the menu bar.** The menu bar may be full. Open Tuck again from Applications to show its settings.

**I use SmartClose.** Tuck works with [SmartClose](https://github.com/mahirozdin/SmartClose). It adds itself and your chosen apps to SmartClose's ignore list, and briefly restarts SmartClose when that list changes. The two apps aren't affiliated.

Still stuck? [Open an issue](https://github.com/Shamygo/Tuck/issues/new/choose).

## Uninstall

1. Click Tuck's icon and choose **Quit Tuck**. Hidden apps and their Dock icons come back.
2. Drag Tuck from Applications to the Trash.
3. If you use SmartClose, remove Tuck and any apps you'd added from its ignore list.

## Privacy

Tuck makes no network requests and collects nothing. Your settings stay on your Mac.

## Build it yourself

You need Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/Shamygo/Tuck.git
cd Tuck
./build.sh
cp -R build/Tuck.app /Applications/
```

`./release.sh` makes the downloadable files, and `Icon/make.sh` redraws the icon.

## License

[MIT](LICENSE). Use it, change it, and share it.
