# Ice Cubes Settings: source

Four settings pages of [IceCubesApp](https://github.com/Dimillian/IceCubesApp) by Thomas Ricouard and contributors, licensed under
the [GNU AGPL 3.0](https://github.com/Dimillian/IceCubesApp/blob/b7886e2d038c2bb04f19f7cf697e0a259c92a0c3/LICENSE).
It is not an official release of that app.

The app in the site's library is built from:

- IceCubesApp at commit [`b7886e2`](https://github.com/Dimillian/IceCubesApp/tree/b7886e2d038c2bb04f19f7cf697e0a259c92a0c3),
  unmodified: `HapticSettingsView.swift`, `SwipeActionsSettingsView.swift` and `ContentSettingsView.swift` from
  `IceCubesApp/App/Tabs/Settings`, the files from `Packages` that `previews.json` lists, and English texts from
  `Localizable.xcstrings`;
- the files in this folder (also under the AGPL 3.0): a first page, and stand-ins for `UserPreferences` and `Visibility`, which
  keep the settings in memory instead of on disk and on a server;
- `engine/` of this repository, at the commit that last changed `site/apps/icecubes-settings.swiftweb`.

To build it, put IceCubesApp beside this repository, then run `./setup.sh` and `./preview.py build icecubes-settings`.
