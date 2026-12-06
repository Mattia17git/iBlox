<div align="center">

<img src="iBlox/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="128" alt="iBlox icon">

# iBlox

**Roblox Studio in your pocket.** Build and publish Roblox experiences from your iPhone or iPad.

[![Build](https://img.shields.io/github/actions/workflow/status/Mattia17git/iBlox/build.yml?branch=main&style=for-the-badge&label=build)](https://github.com/Mattia17git/iBlox/actions/workflows/build.yml)
[![Stars](https://img.shields.io/github/stars/Mattia17git/iBlox?style=for-the-badge&color=335FFF)](https://github.com/Mattia17git/iBlox/stargazers)
[![License](https://img.shields.io/github/license/Mattia17git/iBlox?style=for-the-badge&color=3FBF6F)](LICENSE)

![iOS](https://img.shields.io/badge/iOS-17%2B-000000?style=for-the-badge&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5-F05138?style=for-the-badge&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-SceneKit-1B1C1F?style=for-the-badge)
![Last commit](https://img.shields.io/github/last-commit/Mattia17git/iBlox?style=for-the-badge&color=FF8E3C)

[Features](#features) · [Publishing](#publishing-to-roblox) · [Building](#building) · [Download](https://github.com/Mattia17git/iBlox/releases/latest)

</div>

---

A Roblox experience editor for **iPhone and iPad**, with an interface modeled on Roblox Studio (dark theme, ribbon, Explorer, Properties, Output, Toolbox) adapted for touch.

> iBlox is an independent project and is not affiliated with Roblox Corporation. "Roblox" and "Roblox Studio" are trademarks of Roblox Corporation.

## Features

- **Start page** like Studio: recent experiences, templates (Baseplate, Classic Baseplate, Flat Terrain, Obby, Empty), your public experiences, archive.
- **Create experiences on Roblox** from the app: opens the Creator Hub in an in-app browser, then links the new experience to a project from its link or Place ID.
- **3D viewport** (SceneKit): one finger orbits, two fingers pan, pinch to zoom, double tap to focus.
- **Select / Move / Scale / Rotate** tools with touch handles and grid snapping (studs and degrees are configurable).
- **Parts**: Block, Sphere, Cylinder, Wedge, SpawnLocation, Seat; color, material, transparency, anchoring.
- **Explorer** with the standard services, drag and drop to reparent, context menu (Insert Object, Rename, Duplicate, Group...).
- **Properties** you can edit (Position, Orientation, Size, Color, Material, Anchored...). Unknown properties are preserved.
- **Luau script editor** with syntax highlighting, line numbers, auto-indent and a symbol bar above the keyboard.
- **Play mode with your real avatar**: walk around your place with a mobile thumbstick and jump button, third-person camera (drag to orbit, pinch to zoom). Signed in, your avatar is rebuilt from your public Roblox data (body colors, classic shirt, pants, t-shirt, face, hats and hair as real 3D meshes); otherwise you play as Player1 with the classic Roblox R6 dummy. Unanchored parts fall with physics. Scripts run on Roblox servers after publishing.
- **Fast building**: quick bar to place Blocks, Spheres, Cylinders, Wedges and Spawns by tapping any surface (snapped to the grid and to the face you tap), drag selected parts across surfaces, long-press and drag for box selection, Multi toggle for multi-select.
- **Real publishing** to Roblox through the official **Open Cloud Place Publishing** API.
- **.rbxlx import/export**: open places exported from Studio desktop and send them back.

## Publishing to Roblox

1. Create the experience: in iBlox use **Create on Roblox** (sidebar) or **Create Experience on Roblox** in the Publish screen. Roblox has no public API for creating experiences, so this step happens on the Creator Hub, inside the app's browser.
2. On [create.roblox.com > Open Cloud > API Keys](https://create.roblox.com/dashboard/credentials) create a key with:
   - **universe-places > Write** access for the experience
   - allowed IPs **0.0.0.0/0** (a phone's IP changes all the time)
3. In iBlox: avatar > Settings > paste the key (it stays in the device Keychain).
4. In the editor tap the cloud button > enter the Place ID (the Universe ID is found automatically) > **Publish to Roblox**.

Request used:

```
POST https://apis.roblox.com/universes/v1/{universeId}/places/{placeId}/versions?versionType=Published
x-api-key: <key>
Content-Type: application/xml
<body: the place in .rbxlx format>
```

## Building

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`.

### On a Mac

```bash
brew install xcodegen
xcodegen generate
open iBlox.xcodeproj
```

Set your Team under *Signing & Capabilities* and press Run. Requires Xcode 15+ and iOS 17+.

### From Windows (no Mac)

Push to GitHub: the `.github/workflows/build.yml` workflow builds on a macOS runner and uploads an **unsigned IPA** as an Action artifact. Install it with **Sideloadly** or **AltStore** using your Apple ID (free accounts have to reinstall every 7 days).

## Project layout

```
iBlox/
  App/            entry point, router
  Theme/          Roblox Studio style color palette
  Model/          Instance, PropertyValue (CFrame, Vector3, Color3...), classes, templates
  Serialization/  .rbxlx (XML v4) reader and writer
  Services/       Roblox / Open Cloud APIs, local projects, account, Keychain
  Views/Home/     start page, experiences, templates, settings, create experience
  Editor/         editor state, ribbon, panels, script editor, publishing
  Viewport/       SceneKit scene, gizmos, physics
```

## Known limitations

- Avatars: newer catalog items, layered clothing, dynamic heads and body bundles can't be downloaded without a Roblox login, so they are skipped.

- No local Luau runtime: scripts run on Roblox after publishing.
- Binary `.rbxl` files are not supported (use `.rbxlx`).
- Terrain, MeshPart and Unions are kept in the file but drawn as plain blocks.
- The Creator Store is not available: the Toolbox inserts basic objects.

## Star History

<a href="https://star-history.com/#Mattia17git/iBlox&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=Mattia17git/iBlox&type=Date&theme=dark" />
    <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=Mattia17git/iBlox&type=Date" />
  </picture>
</a>

## License

MIT, see `LICENSE`.

<div align="center">

If you like iBlox, leave a star ⭐

</div>
