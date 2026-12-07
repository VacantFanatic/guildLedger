// Checks that every .tga/.blp file the addon names in a string exists in Media\. Run from the repo root.
const fs = require("fs");
const path = require("path");

const lua = fs
	.readdirSync("GuildLedger")
	.filter((f) => f.endsWith(".lua"))
	.map((f) => fs.readFileSync(path.join("GuildLedger", f), "utf8"))
	.join("\n");
const wanted = new Set();
for (const m of lua.matchAll(/"([A-Za-z0-9_-]+\.(?:tga|blp))"/g)) {
	wanted.add(m[1]);
}
// Chrome.lua builds its names from a prefix per look and a piece name.
const chrome = fs.readFileSync("GuildLedger/Chrome.lua", "utf8");
const prefixes = [...chrome.matchAll(/prefix = "([a-z]+-)"/g)].map((m) => m[1]);
const pieces = (chrome.match(/NAMES = \{([^}]*)\}/) || ["", ""])[1].match(/[a-z]+/g) || [];
for (const prefix of prefixes) {
	for (const piece of pieces) {
		wanted.add(prefix + piece + ".tga");
	}
}
let missing = 0;
for (const file of wanted) {
	if (!fs.existsSync(path.join("GuildLedger", "Media", file))) {
		console.log("missing: GuildLedger/Media/" + file);
		missing++;
	}
}
console.log(wanted.size + " media files named, " + missing + " missing");
process.exit(missing ? 1 : 0);
