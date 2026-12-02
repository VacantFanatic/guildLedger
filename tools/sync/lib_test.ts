import { assertEquals, assertStringIncludes, assertThrows } from "@std/assert";
import {
	buildRecord,
	keyFor,
	luaString,
	parseArgs,
	redact,
	renderImport,
	slugFor,
	toLua,
} from "./lib.ts";

const member = { name: "Larien", surname: "Fallwind", level: 34, rank: 3, classId: 2 };

Deno.test("keys and slugs", () => {
	assertEquals(keyFor("Larien", "Fallwind"), "larien fallwind");
	assertEquals(slugFor("Larien", "Fallwind"), "larien-fallwind");
	assertEquals(slugFor("Sédexus", "Shimizu"), "sédexus-shimizu");
});

Deno.test("a record with a profile keeps the item levels", () => {
	const r = buildRecord(member, { level: 35, averageItemLevel: 40, equippedItemLevel: 38 });
	assertEquals(r, { level: 35, rank: 3, classId: 2, status: "ok", ilvl: 40, equipped: 38 });
});

Deno.test("a profile without item levels leaves them out", () => {
	const r = buildRecord(member, { level: 34 });
	assertEquals(r.ilvl, undefined);
	assertEquals(r.status, "ok");
});

Deno.test("no profile: hidden from level 10, none below", () => {
	assertEquals(buildRecord(member, null).status, "hidden");
	assertEquals(buildRecord({ ...member, level: 7 }, null).status, "none");
	assertEquals(buildRecord(member, null).level, 34);
});

Deno.test("Lua strings are escaped", () => {
	assertEquals(luaString('a "b" \\ c'), '"a \\"b\\" \\\\ c"');
	assertEquals(luaString("line\nbreak"), '"line\\nbreak"');
	assertEquals(luaString("tab\x01"), '"tab\\1"');
});

Deno.test("toLua sorts keys and quotes odd ones", () => {
	const lua = toLua({ b: 1, a: { "x y": true, z: "s" }, skip: undefined });
	assertEquals(lua, '{\n\ta = {\n\t\t["x y"] = true,\n\t\tz = "s",\n\t},\n\tb = 1,\n}');
	assertEquals(toLua({}), "{}");
	assertThrows(() => toLua(Infinity));
	assertThrows(() => toLua(() => 1));
});

Deno.test("the file defines the global the addon reads", () => {
	const text = renderImport({
		generated: 1700000000,
		region: "eu",
		guild: "my-guild",
		members: { "larien fallwind": buildRecord(member, { level: 34, averageItemLevel: 40 }) },
	});
	assertStringIncludes(text, "GuildLedgerImport = {");
	assertStringIncludes(text, "generated = 1700000000,");
	assertStringIncludes(text, '["larien fallwind"] = {');
	assertStringIncludes(text, "ilvl = 40,");
	assertStringIncludes(text, "version = 1,");
});

Deno.test("redact removes secrets from messages", () => {
	assertEquals(redact("bad token abc123 here", ["abc123"]), "bad token [hidden] here");
	assertEquals(redact("nothing", [""]), "nothing");
});

Deno.test("arguments", () => {
	assertEquals(parseArgs(["--guild", "my-guild", "--dry-run", "--delay", "50"]), {
		guild: "my-guild",
		"dry-run": true,
		delay: "50",
	});
});
