// App hotkeys: each one launches its app, or brings it to the front with the
// window that was last focused in it.
// Inspired by https://github.com/Adam13531/AdamsApple/blob/main/hammerspoon/window_navigation.lua

const APP_MODS = ["alt", "shift"]
// Per machine profile: app_hotkeys.personal.js / app_hotkeys.work.js
const APP_HOTKEYS = require("./app_hotkeys.js")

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
