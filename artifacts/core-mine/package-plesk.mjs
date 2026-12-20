import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const projectDir = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(projectDir, "../..");
const flutterWebDir = path.join(projectDir, "core_mine", "build", "web");
const apiDistDir = path.join(repoRoot, "artifacts", "api-server", "dist");
const pleskDir = path.join(repoRoot, "plesk");
const archiveDir = path.join(repoRoot, "generated-artifacts");
const archivePath = path.join(archiveDir, "coremine-plesk.zip");

if (!fs.existsSync(path.join(flutterWebDir, "index.html"))) {
  throw new Error(
    `Flutter Web build not found at ${flutterWebDir}. Run the Flutter build first.`,
  );
}
if (!fs.existsSync(path.join(apiDistDir, "index.mjs"))) {
  throw new Error(
    `API server build not found at ${apiDistDir}. Run pnpm --filter @workspace/api-server run build first.`,
  );
}

fs.rmSync(pleskDir, { recursive: true, force: true });
fs.mkdirSync(path.join(pleskDir, "public"), { recursive: true });
fs.mkdirSync(archiveDir, { recursive: true });

// 1. Copier le site Flutter Web compilé dans plesk/public/
fs.cpSync(flutterWebDir, path.join(pleskDir, "public"), { recursive: true });

// 2. Copier les bundles API Node.js (sans les fichiers .map volumineux)
for (const entry of fs.readdirSync(apiDistDir)) {
  if (entry.endsWith(".map")) continue;
  fs.cpSync(path.join(apiDistDir, entry), path.join(pleskDir, entry), {
    recursive: true,
  });
}

// 3. Point d'entrée CommonJS compatible Phusion Passenger (Plesk Node.js)
fs.writeFileSync(
  path.join(pleskDir, "app.cjs"),
  `// Point de démarrage Phusion Passenger (Plesk) pour CoreMine (API + Flutter Web)
import("./index.mjs").catch((err) => {
  console.error("Failed to start CoreMine server:", err);
  process.exit(1);
});
`,
);

fs.writeFileSync(
  path.join(pleskDir, "package.json"),
  `${JSON.stringify(
    {
      name: "coremine-plesk",
      private: true,
      type: "module",
      engines: { node: ">=18" },
      scripts: { start: "node app.cjs" },
    },
    null,
    2,
  )}\n`,
);

fs.rmSync(archivePath, { force: true });
execFileSync("zip", ["-qr", archivePath, "."], { cwd: pleskDir });

console.log(`Plesk directory ready: ${pleskDir}`);
console.log(`Plesk archive ready: ${archivePath}`);
