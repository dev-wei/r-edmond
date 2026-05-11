#!/usr/bin/env node

const https = require("https");
const fs = require("fs");
const path = require("path");

// ===== Configuration =====

const SCRIPT_DIR = __dirname;
const PROJECT_ROOT = path.join(SCRIPT_DIR, "..");
const PROMPTS_PATH = path.join(SCRIPT_DIR, "texture-prompts.json");
const TEXTURES_DIR = path.join(PROJECT_ROOT, "assets", "textures");
const ENV_PATH = path.join(PROJECT_ROOT, ".env");

const DEFAULT_BEDROCK_REGION = "us-east-1";
const OPENAI_HOST = "api.openai.com";
const OPENAI_PATH = "/v1/images/generations";

// ===== .env loader (no dependencies) =====

function loadEnvFile(filepath) {
  if (!fs.existsSync(filepath)) {
    return;
  }
  const text = fs.readFileSync(filepath, "utf8");
  for (const rawLine of text.split("\n")) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) {
      continue;
    }
    const eq = line.indexOf("=");
    if (eq < 1) {
      continue;
    }
    const key = line.slice(0, eq).trim();
    let value = line.slice(eq + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    if (process.env[key] === undefined) {
      process.env[key] = value;
    }
  }
}

loadEnvFile(ENV_PATH);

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
  console.error("");
  console.error("Required env (depending on provider):");
  console.error("  AWS_BEARER_TOKEN_BEDROCK  for provider=bedrock");
  console.error("  OPENAI_API_KEY            for provider=openai");
  console.error("");
  console.error("Optional: AWS_REGION (default: us-east-1)");
}

function parseSize(size) {
  const m = /^(\d+)x(\d+)$/.exec(size);
  if (!m) {
    return [1024, 1024];
  }
  return [parseInt(m[1], 10), parseInt(m[2], 10)];
}

// ===== Bedrock provider =====

function bedrockBuildBody(model, prompt, size, negativePrompt) {
  if (model.startsWith("stability.")) {
    const body = {
      prompt,
      mode: "text-to-image",
      aspect_ratio: "1:1",
      output_format: "png",
    };
    if (negativePrompt) {
      body.negative_prompt = negativePrompt;
    }
    return body;
  }
  if (model.startsWith("amazon.nova-canvas") || model.startsWith("amazon.titan-image")) {
    const [w, h] = parseSize(size);
    const body = {
      taskType: "TEXT_IMAGE",
      textToImageParams: { text: prompt },
      imageGenerationConfig: {
        numberOfImages: 1,
        height: h,
        width: w,
        cfgScale: 8.0,
      },
    };
    if (negativePrompt) {
      body.textToImageParams.negativeText = negativePrompt;
    }
    return body;
  }
  throw new Error(
    `Unsupported Bedrock model: ${model}. Supported: stability.*, amazon.nova-canvas*, amazon.titan-image*`
  );
}

function bedrockExtractImage(model, parsed) {
  if (model.startsWith("stability.")) {
    if (parsed.finish_reasons && parsed.finish_reasons[0] && parsed.finish_reasons[0] !== "SUCCESS") {
      throw new Error(`finish_reason=${parsed.finish_reasons[0]}`);
    }
    if (!parsed.images || !parsed.images[0]) {
      throw new Error(`Unexpected response shape (no images): ${JSON.stringify(parsed).slice(0, 300)}`);
    }
    return Buffer.from(parsed.images[0], "base64");
  }
  if (parsed.error) {
    throw new Error(`model error: ${parsed.error}`);
  }
  if (!parsed.images || !parsed.images[0]) {
    throw new Error(`Unexpected response shape (no images): ${JSON.stringify(parsed).slice(0, 300)}`);
  }
  return Buffer.from(parsed.images[0], "base64");
}

function bedrockGenerate({ token, region, model, prompt, size, negativePrompt }) {
  return new Promise((resolve, reject) => {
    const body = bedrockBuildBody(model, prompt, size, negativePrompt);
    const json = JSON.stringify(body);
    const options = {
      hostname: `bedrock-runtime.${region}.amazonaws.com`,
      path: `/model/${encodeURIComponent(model)}/invoke`,
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        "Content-Length": Buffer.byteLength(json),
        Authorization: `Bearer ${token}`,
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
          resolve(bedrockExtractImage(model, parsed));
        } catch (err) {
          reject(err);
        }
      });
    });

    req.on("error", reject);
    req.write(json);
    req.end();
  });
}

// ===== OpenAI provider =====

function openaiGenerate({ apiKey, model, prompt, size }) {
  return new Promise((resolve, reject) => {
    // gpt-image-* returns b64 by default; dall-e-* respects response_format.
    const body = { model, prompt, size, n: 1 };
    if (model.startsWith("dall-e")) {
      body.response_format = "b64_json";
    }
    const json = JSON.stringify(body);

    const options = {
      hostname: OPENAI_HOST,
      path: OPENAI_PATH,
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Content-Length": Buffer.byteLength(json),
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
            reject(new Error(`Unexpected response shape: ${JSON.stringify(parsed).slice(0, 300)}`));
            return;
          }
          resolve(Buffer.from(b64, "base64"));
        } catch (err) {
          reject(err);
        }
      });
    });

    req.on("error", reject);
    req.write(json);
    req.end();
  });
}

// ===== Provider dispatch =====

async function generate({ provider, model, prompt, size, negativePrompt, env }) {
  if (provider === "bedrock") {
    if (!env.bedrockToken) {
      throw new Error(
        "AWS_BEARER_TOKEN_BEDROCK is required for provider=bedrock but not set"
      );
    }
    return bedrockGenerate({
      token: env.bedrockToken,
      region: env.region,
      model,
      prompt,
      size,
      negativePrompt,
    });
  }
  if (provider === "openai") {
    if (!env.openaiKey) {
      throw new Error("OPENAI_API_KEY is required for provider=openai but not set");
    }
    return openaiGenerate({ apiKey: env.openaiKey, model, prompt, size });
  }
  throw new Error(`Unknown provider: ${provider}. Supported: bedrock, openai`);
}

// ===== Main =====

async function main() {
  const env = {
    bedrockToken: process.env.AWS_BEARER_TOKEN_BEDROCK || null,
    openaiKey: process.env.OPENAI_API_KEY || null,
    region: process.env.AWS_REGION || DEFAULT_BEDROCK_REGION,
  };

  if (!fs.existsSync(PROMPTS_PATH)) {
    console.error(`Error: prompts file not found at ${PROMPTS_PATH}`);
    process.exit(1);
  }

  const config = JSON.parse(fs.readFileSync(PROMPTS_PATH, "utf8"));
  const {
    provider: defaultProvider,
    model: defaultModel,
    size: defaultSize,
    textures,
    negative_prompt: negativePrompt,
  } = config;

  if (!defaultProvider || !defaultModel || !defaultSize || !textures) {
    console.error(
      "Error: prompts file must contain `provider`, `model`, `size`, and `textures`."
    );
    process.exit(1);
  }

  fs.mkdirSync(TEXTURES_DIR, { recursive: true });

  const ids = Object.keys(textures);
  const targetIds = args.only ? ids.filter((id) => args.only.includes(id)) : ids;

  if (args.only) {
    const unknown = args.only.filter((id) => !ids.includes(id));
    if (unknown.length > 0) {
      console.error(`Error: --only contains unknown ids: ${unknown.join(", ")}`);
      process.exit(1);
    }
  }

  console.log(
    `defaults: provider=${defaultProvider} model=${defaultModel} size=${defaultSize} (region=${env.region})`
  );

  const summary = { generated: 0, skipped: 0, failed: 0 };

  for (const id of targetIds) {
    const entry = textures[id];
    const isObj = typeof entry === "object" && entry !== null;
    const prompt = isObj ? entry.prompt : entry;
    const provider = (isObj && entry.provider) || defaultProvider;
    const model = (isObj && entry.model) || defaultModel;
    const size = (isObj && entry.size) || defaultSize;

    if (!prompt) {
      console.error(`Error: ${id} has no prompt`);
      summary.failed++;
      continue;
    }

    const outputPath = path.join(TEXTURES_DIR, `${id}.png`);
    const exists = fs.existsSync(outputPath);

    if (exists && !args.force) {
      console.log(`skip   ${id}.png (exists; use --force to regenerate)`);
      summary.skipped++;
      continue;
    }

    const overrideParts = [];
    if (provider !== defaultProvider) overrideParts.push(provider);
    if (model !== defaultModel) overrideParts.push(model);
    if (size !== defaultSize) overrideParts.push(size);
    const overrideTag = overrideParts.length > 0 ? ` [${overrideParts.join(" ")}]` : "";

    process.stdout.write(`gen    ${id}.png${overrideTag} ... `);
    try {
      const buffer = await generate({
        provider,
        model,
        prompt,
        size,
        negativePrompt,
        env,
      });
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
