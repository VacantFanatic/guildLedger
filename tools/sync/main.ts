// Fetches your guild's web profiles from the Battle.net API and writes
// GuildLedger/Data/Import.lua for the addon. Run it on your own computer:
// `deno task sync --guild your-guild-slug`. See README.md.
import { createClient, errors } from "@pinta365/blizzard-api";
import {
	buildRecord,
	type ImportRecord,
	keyFor,
	parseArgs,
	type ProfileSummary,
	redact,
	renderImport,
} from "./lib.ts";

const DEFAULT_OUT = "../../GuildLedger/Data/Import.lua";
const REGIONS = ["us", "eu", "kr", "tw"] as const;
type Region = (typeof REGIONS)[number];

function fail(message: string): never {
	console.error(message);
	Deno.exit(1);
}

const args = parseArgs(Deno.args);
const clientId = Deno.env.get("BNET_CLIENT_ID") ?? "";
const clientSecret = Deno.env.get("BNET_CLIENT_SECRET") ?? "";
const region = String(args.region ?? Deno.env.get("BNET_REGION") ?? "eu").toLowerCase();
const guild = String(args.guild ?? Deno.env.get("GUILD_SLUG") ?? "").toLowerCase();
const out = String(args.out ?? DEFAULT_OUT);
const delayMs = Number(args.delay ?? 120);
const dryRun = args["dry-run"] === true;

if (!clientId || !clientSecret) {
	fail("Set BNET_CLIENT_ID and BNET_CLIENT_SECRET (see .env.example).");
}
if (!REGIONS.includes(region as Region)) fail(`Region must be one of: ${REGIONS.join(", ")}.`);
if (!guild) fail('Give your guild\'s slug: --guild "my-guild" (lowercase, spaces as hyphens).');

const secrets = [clientId, clientSecret];
const client = createClient({ region: region as Region, clientId, clientSecret });
const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

function describeError(error: unknown): string {
	if (error instanceof errors.APIError) {
		return `HTTP ${error.statusCode}`;
	}
	const message = error instanceof Error ? error.message : String(error);
	return redact(message, secrets);
}

try {
	const roster = await client.wowForever.guildRoster(guild);
	const members: Record<string, ImportRecord> = {};
	let withProfile = 0;
	let missing = 0;
	console.log(`${roster.members.length} members in ${guild}. Reading profiles...`);

	for (const m of roster.members) {
		const c = m.character;
		const member = {
			name: c.name,
			surname: c.surname,
			level: c.level,
			rank: m.rank,
			classId: c.playable_class.id,
		};
		let profile: ProfileSummary | null = null;
		try {
			const p = await client.wowForever.characterProfile(c.name, c.surname);
			profile = {
				level: p.level,
				averageItemLevel: p.average_item_level,
				equippedItemLevel: p.equipped_item_level,
			};
		} catch (error) {
			if (error instanceof errors.APIError && error.statusCode === 404) {
				profile = null;
			} else {
				fail(`Stopped at ${c.name} ${c.surname}: ${describeError(error)}`);
			}
		}
		members[keyFor(c.name, c.surname)] = buildRecord(member, profile);
		if (profile) withProfile++;
		else missing++;
		await sleep(delayMs);
	}

	const text = renderImport({
		generated: Math.floor(Date.now() / 1000),
		region,
		guild,
		members,
	});
	console.log(`${withProfile} with a profile, ${missing} without (level under 10, or hidden).`);
	if (dryRun) {
		console.log("Dry run: nothing written.");
	} else {
		await Deno.writeTextFile(out, text);
		console.log(`Wrote ${out}`);
	}
} catch (error) {
	fail(`Could not finish: ${describeError(error)}`);
}
