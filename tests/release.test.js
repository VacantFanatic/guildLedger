// Tests for scripts/release.js. Run with: node --test tests/release.test.js
const test = require("node:test");
const assert = require("node:assert");
const r = require("../scripts/release.js");

const TOC = "## Interface: 16001\n## Version: 0.30.0\n## Author: x\n";
const REPO = "https://github.com/o/r";

function log(unreleased) {
	return [
		"# Changelog",
		"",
		"## [Unreleased]",
		unreleased,
		"## [0.30.0] - 2026-12-08",
		"",
		"### Added",
		"",
		"- Old thing.",
		"",
		`[Unreleased]: ${REPO}/compare/v0.30.0...HEAD`,
		`[0.30.0]: ${REPO}/compare/v0.29.1...v0.30.0`,
		"",
	].join("\n");
}

test("nothing under Unreleased means no release", () => {
	assert.strictEqual(r.plan(TOC, log("")).release, false);
	assert.strictEqual(r.plan(TOC, log("\n### Added\n\n")).release, false);
});

test("Added makes a minor release", () => {
	const p = r.plan(TOC, log("\n### Added\n\n- New tab.\n"));
	assert.deepStrictEqual([p.level, p.next], ["minor", "0.31.0"]);
});

test("only Fixed makes a patch release", () => {
	const p = r.plan(TOC, log("\n### Fixed\n\n- A bug.\n"));
	assert.deepStrictEqual([p.level, p.next], ["patch", "0.30.1"]);
});

test("Changed and Deprecated are minor", () => {
	for (const name of ["Changed", "Deprecated"]) {
		const p = r.plan(TOC, log(`\n### ${name}\n\n- Something.\n`));
		assert.strictEqual(p.level, "minor");
	}
});

test("Removed or a BREAKING entry is major, minor while 0.x", () => {
	const removed = r.plan(TOC, log("\n### Removed\n\n- A tab.\n"));
	assert.deepStrictEqual([removed.level, removed.next], ["major", "0.31.0"]);
	const marked = r.plan(
		TOC,
		log("\n### Changed\n\n- BREAKING: saved data moves.\n"),
	);
	assert.strictEqual(marked.next, "0.31.0");
});

test("a breaking change after 1.0 bumps the major number", () => {
	assert.strictEqual(r.nextVersion("1.4.2", "major"), "2.0.0");
	assert.strictEqual(r.nextVersion("1.4.2", "minor"), "1.5.0");
	assert.strictEqual(r.nextVersion("1.4.2", "patch"), "1.4.3");
});

test("the biggest change wins", () => {
	const p = r.plan(
		TOC,
		log("\n### Fixed\n\n- A bug.\n\n### Added\n\n- A tab.\n"),
	);
	assert.strictEqual(p.level, "minor");
});

test("wrapped entries stay with their bullet", () => {
	const s = r.parseSections("\n### Added\n\n- One line\n  and more.\n- Two.\n");
	assert.deepStrictEqual(s.Added, ["One line and more.", "Two."]);
});

test("the changelog moves Unreleased under the new version", () => {
	const out = r.updateChangelog(
		log("\n### Added\n\n- New tab.\n"),
		"0.30.0",
		"0.31.0",
		"2026-12-09",
	);
	assert.match(
		out,
		/## \[Unreleased\]\n\n## \[0\.31\.0\] - 2026-12-09\n\n### Added\n\n- New tab\.\n\n## \[0\.30\.0\]/,
	);
	assert.ok(
		out.includes(
			`[Unreleased]: ${REPO}/compare/v0.31.0...HEAD\n[0.31.0]: ${REPO}/compare/v0.30.0...v0.31.0\n[0.30.0]:`,
		),
	);
	assert.strictEqual(r.plan(TOC, out).release, false);
});

test("the .toc version is rewritten and nothing else", () => {
	assert.strictEqual(
		r.updateToc(TOC, "0.31.0"),
		"## Interface: 16001\n## Version: 0.31.0\n## Author: x\n",
	);
});

test("notes hold only the one version's section", () => {
	const out = r.updateChangelog(
		log("\n### Added\n\n- New tab.\n"),
		"0.30.0",
		"0.31.0",
		"2026-12-09",
	);
	assert.strictEqual(r.notesFor(out, "0.31.0"), "### Added\n\n- New tab.\n");
	assert.throws(() => r.notesFor(out, "9.9.9"));
});

test("the real changelog and .toc parse", () => {
	const fs = require("fs");
	const toc = fs.readFileSync("GuildLedger/GuildLedger.toc", "utf8");
	const changelog = fs.readFileSync("CHANGELOG.md", "utf8");
	assert.doesNotThrow(() => r.plan(toc, changelog));
	assert.doesNotThrow(() => r.notesFor(changelog, r.readVersion(toc)));
});
