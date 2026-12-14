// App hotkeys for the work profile: [key, bundle ID], bound to alt+shift+key.
// The role links the file for the machine's profile as app_hotkeys.js.
// To find a bundle ID: osascript -e 'id of app "Finder"'
// (or codesign -dr - /Applications/FOO.app)
module.exports = [
  ["1", "com.mitchellh.ghostty"],
  ["2", "com.vivaldi.Vivaldi"],
  ["3", "com.google.Chrome"],
  ["4", "com.tinyspeck.slackmacgap"],
  ["5", "dev.whimbrel.desktop"],
  ["6", "md.obsidian"],
  ["7", "dev.dunlin.desktop"],
  ["8", "com.t3tools.t3code"],
  ["9", "com.spotify.client"],
]
