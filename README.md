# FKeyBar

**Make the MacBook Pro Touch Bar act like a real function row.**

Tap a key to do its usual Mac action, like F12 for volume up. Hold **fn** and tap to send the real **F1–F12** key to the app you're using. Every key shows its F-number, so you don't have to count.

![FKeyBar on the Touch Bar](docs/touchbar.png)

Hold **fn** and the keys turn blue and show F1–F12 in large type:

![FKeyBar with fn held](docs/touchbar-fn.png)

| Key | Tap | Hold fn + tap |
|---|---|---|
| F1 / F2 | Screen brightness down / up | F1 / F2 |
| F3 | Mission Control | F3 |
| F4 | Apps (Launchpad on older macOS) | F4 |
| F5 / F6 | Keyboard backlight down / up | F5 / F6 |
| F7 / F8 / F9 | Previous / Play-Pause / Next | F7 / F8 / F9 |
| F10 | Mute | F10 |
| F11 / F12 | Volume down / up | F11 / F12 |

Hold down a volume, brightness or backlight key and it keeps repeating, like the physical keys.

### ProPresenter labels

When **ProPresenter** is the front app, the small gray labels change to what each F-key does in ProPresenter, so you can see which key clears what. The icons and the tap actions stay the same. Hold **fn** and tap to trigger the ProPresenter command.

![FKeyBar while ProPresenter is in front](docs/touchbar-propresenter.png)

| Key | ProPresenter (fn + tap) |
|---|---|
| F1 | Clear All |
| F2 | Clear Slide |
| F3 | Clear Media |
| F4 | Clear Props |
| F5 | Clear Audio |
| F6 | Clear Messages |
| F7 | Clear Announcements |
| F8–F12 | not assigned in ProPresenter, so they keep their F-numbers |

Hold **fn** in ProPresenter and the blue keys show the actions in large white type, so you can see what you're about to trigger.

![FKeyBar with fn held while ProPresenter is in front](docs/touchbar-propresenter-fn.png)

These labels come from ProPresenter 22's **ProPresenter → Key Mappings…** window. If you've changed your own key mappings, edit `proPresenterActions` in `Sources/main.swift` to match, then rebuild.

## Download

Go to **[Releases](../../releases/latest)**:

- **FKeyBar-Universal.zip** runs on both Intel and Apple Silicon. Most people want this one.
- **FKeyBar-Intel.zip** and **FKeyBar-AppleSilicon.zip** are smaller copies for one kind of Mac only.

Needs macOS 13 Ventura or later on a MacBook Pro with a Touch Bar.

## Install

1. Unzip it and drag **FKeyBar.app** into **Applications**.
2. The app isn't notarized by Apple, so the first time you open it, **right-click → Open → Open**. Or run this in Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/FKeyBar.app
   ```
3. When macOS asks, give it **Accessibility** permission: System Settings → Privacy & Security → Accessibility → turn on FKeyBar. FKeyBar needs this to press keys for you.
4. **Change one macOS setting:** System Settings → Keyboard → **Touch Bar Settings…** → set **"Press and hold fn key to"** to **Show App Controls**. With the default ("Show F1, F2, etc. Keys"), macOS draws its own plain F-keys over FKeyBar while fn is held. If this setting isn't changed, the Fn menu shows a warning with a shortcut to fix it.
5. A small **Fn** item appears in the menu bar. That's FKeyBar. It has no Dock icon.

### The Fn menu

- **Restore Standard Touch Bar / Show Function Row** switches between FKeyBar and the normal Touch Bar.
- **Launch at Login** starts FKeyBar automatically.
- **Quit FKeyBar** puts the normal Touch Bar back.

## Tips & troubleshooting

- **Quick test:** hold fn and tap F11. macOS's built-in Show Desktop shortcut should move every window out of the way.
- **Quick-pressing fn opens emoji or dictation:** that's a macOS setting. Change it in System Settings → Keyboard → "Press 🌐 key to". Holding fn while you tap a key works either way.
- **Holding fn shows FKeyBar's labels for a moment, then plain gray F1–F12:** that's macOS's own F-key view drawing over FKeyBar. Set System Settings → Keyboard → Touch Bar Settings → "Press and hold fn key to" to **Show App Controls**.
- **Keys don't do anything:** FKeyBar doesn't have Accessibility permission. If you replaced the app with a new build, macOS treats it as a different app. Reset it and let it ask again:
  ```bash
  tccutil reset Accessibility com.trinitydigitalmedia.FKeyBar
  ```
  Then quit FKeyBar, open it again, and approve the prompt.
- **The Touch Bar went back to normal after sleep:** FKeyBar puts itself back on wake. If it doesn't, choose **Show Function Row** from the Fn menu.
- **Using BetterTouchTool, Pock or MTMR as well:** those apps also take over the Touch Bar, so run only one of them at a time.

## Build it yourself

You need the Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/sempei13/FKeyBar.git
cd FKeyBar
chmod +x build.sh
./build.sh
```

The script builds both Intel and Apple Silicon versions, joins them with `lipo`, and puts these in `dist/`:

- `dist/FKeyBar.app` runs on both Intel and Apple Silicon.
- `dist/Intel/FKeyBar.app` is Intel only.
- `dist/AppleSilicon/FKeyBar.app` is Apple Silicon only.

The apps are signed with a local, ad-hoc signature, not an Apple developer certificate.

## How it works

FKeyBar is one Swift file (`Sources/main.swift`) with no dependencies.

- **Taking over the Touch Bar:** it calls `NSTouchBar presentSystemModalTouchBar:placement:systemTrayItemIdentifier:`. This is the private AppKit call that Pock and MTMR also use to replace the whole Touch Bar. It's declared in `Sources/Bridging.h`. The Touch Bar's private framework, `DFRFoundation`, is loaded while the app runs, so the build doesn't need to link to it.
- **Detecting fn:** it checks `NSEvent.modifierFlags` every 30 ms and relabels the keys when fn is held.
- **Media keys:** these are sent as `NX_KEYTYPE_*` system events, the same ones the physical media keys send, so the normal volume and brightness pop-ups appear.
- **F-keys:** these are sent as keyboard events with the fn flag set, the same as a physical F-key.

To change what a key does, edit the `keys` array near the top of `main.swift` and rebuild.

## License

MIT. See [LICENSE](LICENSE).
