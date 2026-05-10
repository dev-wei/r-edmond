#!/usr/bin/env node

const https = require("https");
const fs = require("fs");
const path = require("path");

// ===== Configuration =====

const SCRIPT_DIR = __dirname;
const PROJECT_ROOT = path.join(SCRIPT_DIR, "..");
const PROMPTS_PATH = path.join(SCRIPT_DIR, "texture-prompts.json");
const TEXTURES_DIR = path.join(PROJECT_ROOT, "assets", "textures");

const OPENAI_HOST = "api.openai.com";
const OPENAI_PATH = "/v1/images/generations";

// ===== Argument parsing =====

const args = { force: false, only: null };
process.argv.slice(2).forEach((arg) => {
  if (arg === "--force") {
    args.force = true;
  } else if (arg.startsWith("--only=")) {
    args.only = arg
      .slice("--only=".length)
      .split(",")
      .map((s) => s.trim())
      .filter((s) => s.length > 0);
  } else if (arg === "--help" || arg === "-h") {
    printUsage();
    process.exit(0);
  } else {
    console.error(`Unknown argument: ${arg}`);
    printUsage();
    process.exit(1);
  }
});

function printUsage() {
  console.error("Usage:");
  console.error("  node scripts/generate-textures.js");
  console.error("  node scripts/generate-textures.js --force");
  console.error("  node scripts/generate-textures.js --only=commercial_1,retail_2");
  console.error("  node scripts/generate-textures.js --only=commercial_1 --force");
  console.error("");
  console.error("Requires environment variable: OPENAI_API_KEY");
}

// ===== OpenAI request =====

function generateImage(apiKey, model, prompt, size) {
  return new Promise((resolve, reject) => {
    const body = JSON.stringify({
      model,
      prompt,
      size,
      n: 1,
      response_format: "b64_json",
    });

    const options = {
      hostname: OPENAI_HOST,
      path: OPENAI_PATH,
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Content-Length": Buffer.byteLength(body),
        Authorization: `Bearer ${apiKey}`,
      },
    };

    const req = https.request(options, (res) => {
      let data = "";
      res.on("data", (chunk) => (data += chunk));
      res.on("end", () => {
        if (res.statusCode !== 200) {
          reject(new Error(`HTTP ${res.statusCode}: ${data.slice(0, 500)}`));
          return;
        }
        try {
          const parsed = JSON.parse(data);
          const b64 = parsed.data && parsed.data[0] && parsed.data[0].b64_json;
          if (!b64) {
            reject(new Error(`Unexpected response shape: ${data.slice(0, 500)}`));
            return;
          }
          resolve(Buffer.from(b64, "base64"));
        } catch (err) {
          reject(new Error(`Failed to parse response: ${err.message}`));
        }
      });
    });

    req.on("error", reject);
    req.write(body);
    req.end();
  });
}

// ===== Main =====

async function main() {
  const apiKey = process.env.OPENAI_API_KEY;
  if (!apiKey) {
    console.error("Error: OPENAI_API_KEY environment variable is required.");
    process.exit(1);
  }

  if (!fs.existsSync(PROMPTS_PATH)) {
    console.error(`Error: prompts file not found at ${PROMPTS_PATH}`);
    process.exit(1);
  }

  const config = JSON.parse(fs.readFileSync(PROMPTS_PATH, "utf8"));
  const { model, size, textures } = config;
  if (!model || !size || !textures) {
    console.error("Error: prompts file must contain `model`, `size`, and `textures`.");
    process.exit(1);
  }

  fs.mkdirSync(TEXTURES_DIR, { recursive: true });

  const ids = Object.keys(textures);
  const targetIds = args.only
    ? ids.filter((id) => args.only.includes(id))
    : ids;

  if (args.only) {
    const unknown = args.only.filter((id) => !ids.includes(id));
    if (unknown.length > 0) {
      console.error(`Error: --only contains unknown ids: ${unknown.join(", ")}`);
      process.exit(1);
    }
  }

  const summary = { generated: 0, skipped: 0, failed: 0 };

  for (const id of targetIds) {
    const outputPath = path.join(TEXTURES_DIR, `${id}.png`);
    const exists = fs.existsSync(outputPath);

    if (exists && !args.force) {
      console.log(`skip   ${id}.png (exists; use --force to regenerate)`);
      summary.skipped++;
      continue;
    }

    process.stdout.write(`gen    ${id}.png ... `);
    try {
      const buffer = await generateImage(apiKey, model, textures[id], size);
      const tmpPath = `${outputPath}.tmp`;
      fs.writeFileSync(tmpPath, buffer);
      fs.renameSync(tmpPath, outputPath);
      process.stdout.write(`OK (${(buffer.length / 1024).toFixed(1)} KB)\n`);
      summary.generated++;
    } catch (err) {
      process.stdout.write(`FAILED\n`);
      console.error(`  ${err.message}`);
      summary.failed++;
    }
  }

  console.log("");
  console.log(
    `Done: ${summary.generated} generated, ${summary.skipped} skipped, ${summary.failed} failed`
  );

  if (summary.failed > 0) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.error("Error:", err.message);
  process.exit(1);
});
