# Assets

Source assets (images, models, audio) used by the game. These are NOT directly synced to Roblox by Rojo — they need to be uploaded to the Roblox Cloud as Decals/Images first, then referenced by asset ID in code.

## Workflow

1. **Add the source file** here (e.g., `loading-screen.png`)
2. **Upload to Roblox**:
   - Open Roblox Studio
   - Go to View → Asset Manager → Images → Add Images
   - Or upload via https://create.roblox.com/dashboard/creations
3. **Copy the asset ID** (looks like `rbxassetid://1234567890`)
4. **Reference in code** (e.g., `ImageLabel.Image = "rbxassetid://1234567890"`)

Track asset IDs in code constants so they're easy to update.

## Conventions

- Images: PNG preferred, 16:9 ratio for fullscreen backgrounds
- Loading screens: 1920×1080 minimum
- Source files committed to git for reference; rendered/exported files (`.rbxm`, etc.) live elsewhere

## Building Facade Textures

See `assets/textures/README.md` for the texture generation + upload workflow.
