// Pure helpers for the sync tool: no network, no files, easy to test.

/** One guild member as read from the web API roster. */
export interface RosterMember {
	name: string;
	surname: string;
	level: number;
	rank: number;
	classId: number;
}

/** The parts of a character profile we keep. */
export interface ProfileSummary {
	level?: number;
	averageItemLevel?: number;
	equippedItemLevel?: number;
}

/** What the addon reads for one character. */
export interface ImportRecord {
	level: number;
	rank: number;
	classId: number;
	/** "ok" has a profile, "hidden" is a 404 at level 10 or more, "none" is below level 10. */
	status: "ok" | "hidden" | "none";
	ilvl?: number;
	equipped?: number;
}

/** The addon looks members up by "first surname" in lowercase. */
export function keyFor(name: string, surname: string): string {
	return `${name} ${surname}`.toLowerCase();
}

/** Lowercase, hyphenated, as the web API wants it: "Larien Fallwind" is "larien-fallwind". */
export function slugFor(name: string, surname: string): string {
	return `${name}-${surname}`.toLowerCase().replace(/\s+/g, "-");
}

/** Builds the record for one member. profile is null when the API had no profile. */
export function buildRecord(member: RosterMember, profile: ProfileSummary | null): ImportRecord {
	const record: ImportRecord = {
		level: member.level,
		rank: member.rank,
		classId: member.classId,
		status: "ok",
	};
	if (!profile) {
		record.status = member.level >= 10 ? "hidden" : "none";
		return record;
	}
	if (profile.level !== undefined) record.level = profile.level;
	if (profile.averageItemLevel !== undefined) record.ilvl = profile.averageItemLevel;
	if (profile.equippedItemLevel !== undefined) record.equipped = profile.equippedItemLevel;
	return record;
}

/** Quotes a string as a Lua literal. */
export function luaString(text: string): string {
	const escaped = text
		.replace(/\\/g, "\\\\")
		.replace(/"/g, '\\"')
		.replace(/\n/g, "\\n")
		.replace(/\r/g, "\\r")
		// deno-lint-ignore no-control-regex
		.replace(/[\x00-\x08\x0b\x0c\x0e-\x1f]/g, (c) => `\\${c.charCodeAt(0)}`);
	return `"${escaped}"`;
}

const IDENTIFIER = /^[A-Za-z_][A-Za-z0-9_]*$/;

/** Writes a plain value as Lua with sorted keys, so the same data always gives the same file. */
export function toLua(value: unknown, depth = 0): string {
	const pad = "\t".repeat(depth + 1);
	const end = "\t".repeat(depth);
	if (value === null || value === undefined) return "nil";
	if (typeof value === "number") {
		if (!Number.isFinite(value)) throw new Error("Cannot write a non-finite number");
		return String(value);
	}
	if (typeof value === "boolean") return value ? "true" : "false";
	if (typeof value === "string") return luaString(value);
	if (typeof value === "object") {
		const entries = Object.entries(value as Record<string, unknown>)
			.filter(([, v]) => v !== undefined)
			.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
		if (entries.length === 0) return "{}";
		const lines = entries.map(([k, v]) => {
			const key = IDENTIFIER.test(k) ? k : `[${luaString(k)}]`;
			return `${pad}${key} = ${toLua(v, depth + 1)},`;
		});
		return `{\n${lines.join("\n")}\n${end}}`;
	}
	throw new Error(`Cannot write a ${typeof value} as Lua`);
}

export interface ImportFile {
	generated: number;
	region: string;
	guild: string;
	members: Record<string, ImportRecord>;
}

/** The text of Data/Import.lua. */
export function renderImport(data: ImportFile): string {
	const body = toLua({ version: 1, ...data });
	return [
		"-- Written by tools/sync. Do not edit, and do not commit this file:",
		"-- it lists your guild. Run the tool again to refresh it.",
		`GuildLedgerImport = ${body}`,
		"",
	].join("\n");
}

/** Replaces any secret in a message, so errors can be printed safely. */
export function redact(text: string, secrets: string[]): string {
	let out = text;
	for (const secret of secrets) {
		if (secret) out = out.split(secret).join("[hidden]");
	}
	return out;
}

/** Reads "--name value" and "--flag" arguments. */
export function parseArgs(args: string[]): Record<string, string | true> {
	const out: Record<string, string | true> = {};
	for (let i = 0; i < args.length; i++) {
		const arg = args[i];
		if (!arg.startsWith("--")) continue;
		const key = arg.slice(2);
		const next = args[i + 1];
		if (next !== undefined && !next.startsWith("--")) {
			out[key] = next;
			i++;
		} else {
			out[key] = true;
		}
	}
	return out;
}
