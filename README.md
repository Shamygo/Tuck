<p align="center"><img src="Icon/preview.png" width="160" alt="Tuck icon"></p>

# Tuck

Tuck is a Mac menu bar app. Pick the apps you want, and clicking their red button hides them instead of closing them. They keep running with no Dock icon, and you bring them back from the menu bar.

## Features

- Choose which apps Tuck manages.
- See every hidden app in the menu bar, and click one to bring it back.
- Quit an app normally (hold Option in the menu) or force quit it.
- Hold Option while clicking the red button to really close a window.
- Works alongside [SmartClose](https://github.com/mahirozdin/SmartClose). See below.

## Install

You need macOS 14 or later and Apple's command line tools (`xcode-select --install`). Tuck has only been tested on macOS 27.3 with Apple silicon.

```bash
git clone https://github.com/Shamygo/Tuck.git
cd Tuck
./build.sh
cp -R build/Tuck.app /Applications/
open /Applications/Tuck.app
```

Then turn on Tuck in **System Settings > Privacy & Security > Accessibility**. If it isn't listed, click **+** and add it from Applications. Tuck needs this to notice clicks on red buttons and to hide windows.

If you don't have a code signing certificate, the build is signed ad hoc. That works, but you'll need to grant Accessibility access again after each rebuild.

## Good to know

- **Managed apps have no Dock icon the whole time they run**, not only when hidden. macOS only lets an icon be left off at launch, so Tuck quits and reopens an app that starts normally. If you opened it with a file or link, open that again.
- While an app has no Dock icon, it has no menus at the top of the screen and isn't in Command-Tab. Untick **No Dock icon** for an app to keep both and only hide its windows.
- Icons you've pinned to the Dock stay there until you remove them.
- The red button hides all of an app's windows, not just one.
- Force Quit is immediate, and unsaved work is lost.
- Some apps turn their own Dock icon back on.
- The Dock feature uses an undocumented macOS option and could stop working in a future update. Tuck never modifies other apps' files.

### SmartClose

If SmartClose is installed, Tuck adds itself and your chosen apps to SmartClose's ignore list, and removes them when you take them out of Tuck. SmartClose only reads that list at launch, so Tuck restarts it when the list changes. Tuck isn't affiliated with SmartClose.

## Privacy

Tuck makes no network requests and collects nothing. Your settings stay on your Mac.

## License

[MIT](LICENSE)
