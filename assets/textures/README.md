# Building Facade Textures

12 tileable PNGs (3 variants per building type × 4 types: commercial, residential, retail, other). Used by `src/server/mapbuilder/BuildingBuilder.luau` to texture every wall.

## Pipeline

1. **Generate** PNGs via image-gen API (Bedrock or OpenAI)
2. **Upload** to Roblox via Studio's Asset Manager (manual drag-and-drop)
3. **Wire** the asset IDs into the codebase via a JSON pipe

The single source of truth for asset IDs is `assets/asset-ids.json`. `BuildingTextures.luau` is auto-generated from it.

## 1. Generate textures

Generation calls AWS Bedrock or OpenAI image models. Prompts live in `scripts/texture-prompts.json` — edit them there.

The script reads `AWS_BEARER_TOKEN_BEDROCK` (or `OPENAI_API_KEY`) from `.env` at the project root. `.env` is gitignored. To set up:

1. `cp .env.example .env` (if you don't already have one)
2. Open `.env` and paste your token
3. Save

```bash
# Generate any missing PNG (default; skips files that already exist)
node scripts/generate-textures.js

# Force regenerate all 12
node scripts/generate-textures.js --force

# Regenerate one or more by id (the keys in texture-prompts.json)
node scripts/generate-textures.js --only=commercial_1
node scripts/generate-textures.js --only=commercial_1,retail_2 --force
```

Generated PNGs are committed to git (~6 MB total).

## 2. Upload to Roblox via Asset Manager

This must be done through Studio. The Open Cloud `assets:create` API uploads to your *user library* (private to your account, not usable in places). Studio's Asset Manager uploads to the *experience*, which is what we need for in-place use.

Steps:
1. Open the project in Roblox Studio
2. **View → Asset Manager → Images → Add Images**
3. Drag/select all 12 PNGs from `assets/textures/`
4. Wait for upload + moderation (usually seconds for safe content)

## 3. Wire asset IDs into the code

After upload, collect the asset IDs from Studio's Asset Manager (right-click each → **Copy ID to Clipboard**) and pipe them into `wire-asset-ids.js`:

```bash
echo '{
    "commercial_1": "rbxassetid://12345",
    "commercial_2": "rbxassetid://67890",
    ...
}' | node scripts/wire-asset-ids.js
```

The script:
- Updates `assets/asset-ids.json`
- Regenerates `src/server/mapbuilder/BuildingTextures.luau`

After that, build (`rojo build -o r-edmond.rbxlx`) or rely on Rojo serve, then press **Play** in Studio. Textures render on buildings.

## Tuning a prompt

1. Edit the prompt in `scripts/texture-prompts.json`
2. `node scripts/generate-textures.js --only=<id> --force`
3. Open the resulting `<id>.png` in Preview to inspect
4. Iterate until satisfactory
5. Re-upload to Roblox via Asset Manager (replacing or adding alongside the old image)
6. Get the new ID and re-wire it: `echo '{"<id>":"rbxassetid://NEW"}' | node scripts/wire-asset-ids.js`

## Why not Open Cloud upload?

Roblox's Open Cloud API can upload assets but only to your user library. Those assets are private and not loadable in places, even places you own. The API doesn't expose any way to publish or share them with a place programmatically as of this writing. Studio's Asset Manager UI is the only path that creates place-usable image assets.

If Roblox ever exposes an "associate asset with universe" Open Cloud endpoint, this README will get a `scripts/upload-textures.js` again.
