// Views take colours from UI.TOKENS. Raw colour literals live only in the
// allowlist: UI.lua (the palette itself) and Probe.lua (a diagnostic tool).
// Run with: node --test tests/colors.test.js
const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");

const DIR = path.join(__dirname, "..", "GuildLedger");
const ALLOWED = new Set(["UI.lua", "Probe.lua"]);
const RAW = [
	/\|cff[0-9a-fA-F]{6}/, // inline colour code
	/SetColorTexture\(\s*1,\s*1,\s*1/, // raw white overlay
	/\{\s*0?\.\d+,\s*\d?\.?\d*,\s*\d?\.?\d*\s*[,}]/, // rgb table literal
];

test("views contain no raw colour literals", () => {
	const hits = [];
	for (const name of fs.readdirSync(DIR).filter((f) => f.endsWith(".lua"))) {
		if (ALLOWED.has(name)) continue;
		fs.readFileSync(path.join(DIR, name), "utf8")
			.split("\n")
			.forEach((line, i) => {
				if (RAW.some((re) => re.test(line))) hits.push(`${name}:${i + 1}`);
			});
	}
	assert.deepStrictEqual(hits, []);
});
