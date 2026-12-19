import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const projectDir = path.dirname(fileURLToPath(import.meta.url));
const flutterWebDir = path.join(projectDir, "core_mine", "build", "web");
const outputDir = path.join(projectDir, "dist", "plesk");
const archiveDir = path.resolve(projectDir, "../../generated-artifacts");
const archivePath = path.join(archiveDir, "coremine-plesk.zip");
const migrationName = "20261219120000_optional_referral_code.sql";
const migrationPath = path.join(projectDir, "supabase", "migrations", migrationName);

if (!fs.existsSync(path.join(flutterWebDir, "index.html"))) {
  throw new Error(
    `Flutter Web build not found at ${flutterWebDir}. Run the Flutter build first.`,
  );
}

fs.rmSync(outputDir, { recursive: true, force: true });
fs.mkdirSync(path.join(outputDir, "public"), { recursive: true });
fs.mkdirSync(path.join(outputDir, "database-migrations"), { recursive: true });
fs.mkdirSync(archiveDir, { recursive: true });
fs.cpSync(flutterWebDir, path.join(outputDir, "public"), { recursive: true });
fs.copyFileSync(path.join(projectDir, "server.js"), path.join(outputDir, "server.js"));
fs.copyFileSync(path.join(projectDir, "PLESK.md"), path.join(outputDir, "README_PLESK.md"));
fs.copyFileSync(
  migrationPath,
  path.join(outputDir, "database-migrations", migrationName),
);
fs.writeFileSync(
  path.join(outputDir, "package.json"),
  `${JSON.stringify(
    {
      name: "coremine-plesk",
      private: true,
      type: "module",
      engines: { node: ">=18" },
      scripts: { start: "node server.js" },
    },
    null,
    2,
  )}\n`,
);

fs.rmSync(archivePath, { force: true });
execFileSync("zip", ["-qr", archivePath, "."], { cwd: outputDir });

console.log(`Plesk package created: ${archivePath}`);
