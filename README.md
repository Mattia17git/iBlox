# iBlox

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
- **Play**: physics test (unanchored parts fall). Scripts run on Roblox servers after publishing.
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

- No local Luau runtime: scripts run on Roblox after publishing.
- Binary `.rbxl` files are not supported (use `.rbxlx`).
- Terrain, MeshPart and Unions are kept in the file but drawn as plain blocks.
- The Creator Store is not available: the Toolbox inserts basic objects.

## License

MIT, see `LICENSE`.
