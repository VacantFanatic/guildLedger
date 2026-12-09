# GuildLedger art brief (for Gemini or another image tool)

The Horde look uses four images in `GuildLedger/Media/`. Working versions
are drawn in code already (`hd-*.tga`); this brief is for richer replacements.
Send the PNGs back to Claude and they are converted to TGA, resized and
keyed to transparency. Keep the file names.

> Used so far: `hd-banner`, `hd-corner` and `hd-spikes` from Gemini. The
> sigil Gemini returned was Blizzard's actual Horde emblem, so the title
> sigil is cut from the banner's fang medallion instead. If you want a
> separate sigil, re-prompt with "an original orcish fang crest, not the
> Warcraft Horde logo".

## Rules for every image

- Flat background of pure magenta `#FF00FF`, nothing else in that colour. The
  tool cannot output transparency; the magenta is removed afterwards.
- No text, letters, watermarks or borders. Hard-edged shapes read best at
  small sizes; avoid fine detail and soft glow.
- Palette: forge iron `#140F0D`, rust iron `#3A2A24` to `#6B5246`, bone
  `#E9DFCF`, blood red `#C0352E` (shadow `#601412`, light `#E25C4E`), brass
  `#D9A441`. Lit from the upper left.
- Style: orcish war craft. Riveted iron, jagged spikes, hide and rope, red
  cloth, tusks. Original design: do not copy the Blizzard Horde emblem.
- Ask for a square or the exact ratio below, at 1024 px on the long side or
  larger; the result is shrunk to the size in the table.

## The images

| File        | Final size | Ratio | Notes                                                                                                                                               |
| ----------- | ---------- | ----- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `hd-spikes` | 128 x 64   | 2:1   | Must tile left to right: the left and right edges must match exactly. A row of iron spikes of two heights rising from a riveted band at the bottom. |
| `hd-corner` | 64 x 64    | 1:1   | An L-shaped iron bracket for a bottom-left window corner, with a spike and a red gem.                                                               |
| `hd-sigil`  | 128 x 128  | 1:1   | A round spiked iron medallion with a red field and a black angular fang or tusk mark. Reads at 44 px.                                               |
| `hd-banner` | 128 x 256  | 1:2   | A hanging red war banner on an iron crossbar with end spikes, swallowtail bottom, black trim, the sigil on the cloth.                               |

## Prompts

Use these as written; add "orthographic front view, game UI asset, flat
colour, clean vector-like shapes".

**hd-spikes**

> Seamless horizontally tiling strip of jagged dark iron spikes of two
> different heights rising from a riveted iron band with brass rivets, rusted
> iron colours, thin blood red trim line along the bottom, lit from the upper
> left, on a flat pure magenta #FF00FF background, 2:1 aspect ratio.

**hd-corner**

> A single L-shaped riveted iron corner bracket for a game window frame, one
> long spike pointing up and one pointing right, a small blood red gem set in
> the corner, rusted iron with lit upper-left edges, on a flat pure magenta
> #FF00FF background, square.

**hd-sigil**

> A round medallion: a ring of twelve short iron spikes around a dark iron
> rim, a blood red enamel field, and a black angular fang crest made of two
> curved tusks and a diamond, orcish style, original design, flat shapes with
> a subtle upper-left highlight, on a flat pure magenta #FF00FF background,
> square.

**hd-banner**

> A hanging war banner: a rusted iron crossbar with a spike at each end, a
> blood red cloth with a swallowtail bottom edge, black stitched trim, a
> spiked iron medallion with a black fang crest in the middle of the cloth,
> slight cloth fold shading, on a flat pure magenta #FF00FF background, tall
> 1:2 portrait aspect ratio.

## When the images come back

Put the four PNGs somewhere Claude can read (attach them to the chat). They
are converted with Pillow: magenta keyed to transparent with a soft edge,
resized to the sizes above, saved as uncompressed 32-bit TGA into
`GuildLedger/Media/`. `hd-spikes` is checked for a clean seam.

## Pixel set (`px-*`)

Second Gemini set in pixel-art style, magenta background keyed out and
downsampled on the logical pixel grid: `px-banner` 123x165, `px-sigil` 48x48
(Horde crest, used as is for the guild's personal use), `px-corner` 40x40,
`px-spikes` 37x45 (tiles horizontally).
