// Release helper. It reads the Unreleased part of CHANGELOG.md, works out the
// next version, and rewrites the .toc and the changelog for it.
//
//   node scripts/release.js plan          print the plan as JSON
//   node scripts/release.js write         apply it to the files
//   node scripts/release.js notes 0.31.0  print one version's changelog notes
//
// Version rules (Keep a Changelog headings under "Unreleased"):
//   - an entry that says BREAKING, or a "Removed" section: major, but while
//     the version is 0.x it is a minor bump
//   - an "Added", "Changed" or "Deprecated" section: minor
//   - only "Fixed" or "Security": patch
//   - nothing listed: no release
const fs = require("fs");

const TOC = "GuildLedger/GuildLedger.toc";
const CHANGELOG = "CHANGELOG.md";
const UNRELEASED = /^## \[Unreleased\][^\n]*\n/m;

function readVersion(toc) {
	const m = toc.match(/^## Version: *(\d+\.\d+\.\d+)\s*$/m);
	if (!m) {
		throw new Error("no '## Version: x.y.z' line in the .toc");
	}
	return m[1];
}

// The text between "## [Unreleased]" and the next version heading.
function unreleasedBody(changelog) {
	const start = changelog.match(UNRELEASED);
	if (!start) {
		throw new Error("CHANGELOG.md has no '## [Unreleased]' heading");
	}
	const from = start.index + start[0].length;
	const rest = changelog.slice(from);
	const next = rest.search(/^(## \[|\[[^\]]+\]: )/m);
	return next === -1 ? rest : rest.slice(0, next);
}

// { Added: ["entry", ...], Fixed: [...] } from the Unreleased text.
function parseSections(body) {
	const sections = {};
	let current = null;
	for (const line of body.split("\n")) {
		const heading = line.match(/^### (.+?)\s*$/);
		if (heading) {
			current = heading[1];
			sections[current] = sections[current] || [];
		} else if (current && /^- /.test(line)) {
			sections[current].push(line.slice(2));
		} else if (current && /^\s+\S/.test(line)) {
			const items = sections[current];
			if (items.length > 0) {
				items[items.length - 1] += " " + line.trim();
			}
		}
	}
	for (const key of Object.keys(sections)) {
		if (sections[key].length === 0) {
			delete sections[key];
		}
	}
	return sections;
}

function bumpLevel(sections) {
	const names = Object.keys(sections);
	if (names.length === 0) {
		return null;
	}
	const breaking = names.some(
		(name) =>
			name === "Removed" || sections[name].some((e) => /breaking/i.test(e)),
	);
	if (breaking) {
		return "major";
	}
	const feature = ["Added", "Changed", "Deprecated"].some((n) => sections[n]);
	return feature ? "minor" : "patch";
}

function nextVersion(current, level) {
	let [major, minor, patch] = current.split(".").map(Number);
	// Before 1.0 a breaking change only moves the minor number.
	if (level === "major" && major === 0) {
		level = "minor";
	}
	if (level === "major") {
		return `${major + 1}.0.0`;
	}
	if (level === "minor") {
		return `${major}.${minor + 1}.0`;
	}
	return `${major}.${minor}.${patch + 1}`;
}

function plan(toc, changelog) {
	const current = readVersion(toc);
	const sections = parseSections(unreleasedBody(changelog));
	const level = bumpLevel(sections);
	if (!level) {
		return { release: false, current, sections };
	}
	return {
		release: true,
		current,
		level,
		next: nextVersion(current, level),
		sections,
	};
}

function today() {
	return new Date().toISOString().slice(0, 10);
}

// Moves the Unreleased notes under a dated heading and fixes the compare
// links at the bottom of the file.
function updateChangelog(changelog, current, next, date) {
	const heading = changelog.match(UNRELEASED);
	const body = unreleasedBody(changelog);
	const from = heading.index + heading[0].length;
	const tail = changelog.slice(from + body.length);
	let out =
		changelog.slice(0, heading.index) +
		"## [Unreleased]\n\n" +
		`## [${next}] - ${date}\n` +
		body.replace(/\s+$/, "\n") +
		"\n" +
		tail;
	const link = out.match(
		/^\[Unreleased\]: (.+?)\/compare\/v[^.]+\.[^.]+\.[^.]+\.\.\.HEAD$/m,
	);
	if (link) {
		const repo = link[1];
		out = out.replace(
			link[0],
			`[Unreleased]: ${repo}/compare/v${next}...HEAD\n` +
				`[${next}]: ${repo}/compare/v${current}...v${next}`,
		);
	}
	return out;
}

function updateToc(toc, next) {
	return toc.replace(/^## Version: *\S+/m, `## Version: ${next}`);
}

// The changelog text for one released version, for the release notes.
function notesFor(changelog, version) {
	const escaped = version.replace(/\./g, "\\.");
	const start = changelog.match(
		new RegExp(`^## \\[${escaped}\\][^\\n]*\\n`, "m"),
	);
	if (!start) {
		throw new Error(`CHANGELOG.md has no section for ${version}`);
	}
	const rest = changelog.slice(start.index + start[0].length);
	const end = rest.search(/^(## \[|\[[^\]]+\]: )/m);
	return (end === -1 ? rest : rest.slice(0, end)).trim() + "\n";
}

function write(date) {
	const toc = fs.readFileSync(TOC, "utf8");
	const changelog = fs.readFileSync(CHANGELOG, "utf8");
	const result = plan(toc, changelog);
	if (!result.release) {
		return result;
	}
	fs.writeFileSync(TOC, updateToc(toc, result.next));
	fs.writeFileSync(
		CHANGELOG,
		updateChangelog(changelog, result.current, result.next, date || today()),
	);
	return result;
}

function main(argv) {
	const [command, arg] = argv;
	if (command === "plan") {
		const toc = fs.readFileSync(TOC, "utf8");
		const changelog = fs.readFileSync(CHANGELOG, "utf8");
		console.log(JSON.stringify(plan(toc, changelog)));
	} else if (command === "write") {
		console.log(JSON.stringify(write()));
	} else if (command === "notes" && arg) {
		process.stdout.write(notesFor(fs.readFileSync(CHANGELOG, "utf8"), arg));
	} else {
		console.error(
			"usage: node scripts/release.js plan | write | notes <version>",
		);
		process.exit(2);
	}
}

if (require.main === module) {
	main(process.argv.slice(2));
}

module.exports = {
	readVersion,
	parseSections,
	bumpLevel,
	nextVersion,
	plan,
	updateChangelog,
	updateToc,
	notesFor,
};
