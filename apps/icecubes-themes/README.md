# Ice Cubes Themes: source

The theme picker of [IceCubesApp](https://github.com/Dimillian/IceCubesApp) by Thomas Ricouard and contributors, licensed under
the [GNU AGPL 3.0](https://github.com/Dimillian/IceCubesApp/blob/b7886e2d038c2bb04f19f7cf697e0a259c92a0c3/LICENSE).
It is not an official release of that app.

The app in the site's library is built from:

- IceCubesApp at commit [`b7886e2`](https://github.com/Dimillian/IceCubesApp/tree/b7886e2d038c2bb04f19f7cf697e0a259c92a0c3),
  unmodified: `Theme.swift`, `ColorSet.swift`, `Resources/Colors.swift` and `Views/ThemePreviewView.swift` from
  `Packages/DesignSystem/Sources/DesignSystem`, and English texts from `Localizable.xcstrings`;
- `Main.swift` in this folder, which opens the screen by itself (also under the AGPL 3.0);
- `engine/` of this repository, at commit [`cbaa14f`](https://github.com/WennYanto/swiftui-web-previews/tree/cbaa14f).

To build it, put IceCubesApp beside this repository, then run `./setup.sh` and `./preview.py build icecubes-themes`.
