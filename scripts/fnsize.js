// Warns about Lua functions longer than a limit. Relies on stylua's tab
// indentation: a function opened at depth N closes at the next "end" line at
// the same depth. A function line ending in "-- fnsize: allow" is exempt
// (existing large builders; split them when next touched). Usage: node scripts/fnsize.js [limit] [dir]
const fs = require("fs");
const path = require("path");

const limit = Number(process.argv[2]) || 150;
const dir = process.argv[3] || "GuildLedger";
let failed = 0;

for (const file of fs.readdirSync(dir).filter((f) => f.endsWith(".lua"))) {
	const lines = fs.readFileSync(path.join(dir, file), "utf8").split("\n");
	lines.forEach((line, i) => {
		const open = line.match(/^(\t*)(?:local\s+)?function\b/);
		const anon = line.match(/^(\t*).*\bfunction\s*\([^)]*\)\s*$/);
		const m = open || anon;
		if (!m || /fnsize: allow/.test(line) || /\bend\)?[,;]?\s*$/.test(line)) return;
		const close = new RegExp("^" + m[1] + "end\\b");
		for (let j = i + 1; j < lines.length; j++) {
			if (close.test(lines[j])) {
				const size = j - i + 1;
				if (size > limit) {
					console.log(
						`${dir}/${file}:${i + 1}: function is ${size} lines (max ${limit})`,
					);
					failed++;
				}
				break;
			}
		}
	});
}
process.exit(failed ? 1 : 0);
