// Writes GuildLedger/Media/ui-gear.tga: a flat white gear on transparent, so the
// addon can tint it. Run from the repo root: node scripts/gear-glyph.js
const fs = require("fs");

const SIZE = 64;
const SS = 4; // supersampling per axis, for soft edges
const TEETH = 8;
const R_BODY = 0.62; // body radius, as a fraction of half the size
const R_TOOTH = 0.92; // tooth tip radius
const R_HOLE = 0.26;
const TOOTH_HALF = Math.PI / TEETH / 2; // half the angular width of a tooth

function inside(x, y) {
	const r = Math.hypot(x, y);
	if (r < R_HOLE) return false;
	if (r <= R_BODY) return true;
	if (r > R_TOOTH) return false;
	const step = (2 * Math.PI) / TEETH;
	let a = Math.atan2(y, x) % step;
	if (a < 0) a += step;
	return Math.abs(a - step / 2) <= TOOTH_HALF * 1.1;
}

const px = Buffer.alloc(SIZE * SIZE * 4);
for (let j = 0; j < SIZE; j++) {
	for (let i = 0; i < SIZE; i++) {
		let hit = 0;
		for (let sy = 0; sy < SS; sy++) {
			for (let sx = 0; sx < SS; sx++) {
				const x = ((i + (sx + 0.5) / SS) / SIZE) * 2 - 1;
				const y = ((j + (sy + 0.5) / SS) / SIZE) * 2 - 1;
				if (inside(x, y)) hit++;
			}
		}
		// TGA rows run bottom to top; pixels are BGRA
		const o = ((SIZE - 1 - j) * SIZE + i) * 4;
		px[o] = px[o + 1] = px[o + 2] = 255;
		px[o + 3] = Math.round((hit / (SS * SS)) * 255);
	}
}

const head = Buffer.alloc(18);
head[2] = 2; // uncompressed true colour
head.writeUInt16LE(SIZE, 12);
head.writeUInt16LE(SIZE, 14);
head[16] = 32;
head[17] = 8; // 8 alpha bits, bottom-left origin
fs.writeFileSync("GuildLedger/Media/ui-gear.tga", Buffer.concat([head, px]));
console.log("wrote GuildLedger/Media/ui-gear.tga");
