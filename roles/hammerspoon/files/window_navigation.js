// App hotkeys: each one launches its app, or brings it to the front with the
// window that was last focused in it.
// Inspired by https://github.com/Adam13531/AdamsApple/blob/main/hammerspoon/window_navigation.lua

// To find a bundle ID: osascript -e 'id of app "Finder"'
// (or codesign -dr - /Applications/FOO.app)
const APP_MODS = ["alt", "shift"]
const APP_HOTKEYS = [
  ["1", "com.mitchellh.ghostty"],
  ["2", "com.vivaldi.Vivaldi"],
  ["3", "com.google.Chrome"],
  ["4", "com.tinyspeck.slackmacgap"],
  // ["5", "com.postmanlabs.mac"],
  ["5", "dev.whimbrel.desktop"],
  ["6", "md.obsidian"],
  // ["7", "com.jetbrains.datagrip"],
  // ["7", "org.jkiss.dbeaver.core.product"],
  ["7", "dev.dunlin.desktop"],
  // ["8", "com.jetbrains.PhpStorm"],
  ["8", "com.t3tools.t3code"],
  ["9", "com.spotify.client"],
]

// Activating a running app brings back its most recently focused window, so
// launchOrFocus covers both "start it" and "switch back to where I was".
function focusApp(bundleID) {
  hs.application.launchOrFocus(bundleID).then((ok) => {
    if (!ok) {
      console.log(`window_navigation: could not launch or focus ${bundleID}`)
    }
  })
}

for (const [key, bundleID] of APP_HOTKEYS) {
  console.log(`Mapping ${APP_MODS.join("+")}+${key} → ${bundleID}`)
  hs.hotkey.bind(APP_MODS, key, () => focusApp(bundleID), null, null)
}

// Block ⌘H. It just annoys me.
hs.hotkey.bind(["cmd"], "h", () => {
  hs.ui.alert("Hammerspoon blocked ⌘H 🔥").show()
}, null, null)
