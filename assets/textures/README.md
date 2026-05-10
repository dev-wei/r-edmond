# Building Facade Textures

12 seamless tileable PNGs (3 variants per building type × 4 types). Used by `src/server/mapbuilder/BuildingBuilder.luau` to texture every wall.

## Generating textures

Generation calls AWS Bedrock image models (default: `stability.sd3-5-large-v1:0`). The model id and prompts live in `scripts/texture-prompts.json` — edit them there, never in the script.

The script reads `AWS_BEARER_TOKEN_BEDROCK` from a `.env` file at the project root (or from the shell environment if set there). `.env` is gitignored. To set it up:

1. `cp .env.example .env` (if you don't already have one)
2. Open `.env` and paste your Bedrock long-term bearer token after `AWS_BEARER_TOKEN_BEDROCK=`
3. (Optional) Set `AWS_REGION=` if you don't want the default `us-east-1`
4. Save

Supported models: any Bedrock image model in the `stability.*`, `amazon.nova-canvas*`, or `amazon.titan-image*` families. Switch by changing `model` in `scripts/texture-prompts.json`.

```bash
# Generate any missing PNG (default; skips files that already exist)
node scripts/generate-textures.js

# Force regenerate all 12
node scripts/generate-textures.js --force

# Regenerate one or more by id (the keys in texture-prompts.json)
node scripts/generate-textures.js --only=commercial_1
node scripts/generate-textures.js --only=commercial_1,retail_2 --force
```

Generated PNGs are committed to git (~6 MB total) so they serve as a visual reference for the upload step below.

## Uploading to Roblox

Roblox does not allow programmatic asset uploads from external tooling. After generation:

1. Open Studio with the project
2. View → Asset Manager → Images → Add Images
3. Select all 12 PNGs from `assets/textures/`
4. Wait for upload + moderation (usually seconds for safe content)
5. For each uploaded image, right-click → Copy Asset ID
6. Paste each ID into `src/server/mapbuilder/BuildingTextures.luau` (replace the `rbxassetid://0` placeholder for the matching key)

The code is safe to merge before upload — placeholder IDs cause `applyTexture` to no-op, leaving buildings flat-colored as before.

## Tuning a prompt

1. Edit the prompt in `scripts/texture-prompts.json`
2. `node scripts/generate-textures.js --only=<id> --force`
3. Open the resulting `<id>.png` in Preview to inspect
4. Iterate until satisfactory
5. Commit the PNG and re-upload to Roblox if you'd already pasted the asset ID
