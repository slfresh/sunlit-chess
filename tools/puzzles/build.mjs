// Picks about 100,000 puzzles from the Lichess puzzle database (CC0) for the app.
//   node build.mjs lichess_db_puzzle.csv.zst ../../apps/mobile/assets/puzzles
// Keeps well-tested, well-liked puzzles, spread evenly over the ratings. The same input always gives the same output.
import { closeSync, createReadStream, fstatSync, mkdirSync, openSync, readdirSync, readSync, rmSync, writeFileSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { Readable } from 'node:stream';
import { createZstdDecompress, gzipSync, zstdDecompressSync } from 'node:zlib';
import { join } from 'node:path';

const [source, target] = process.argv.slice(2);
if (!source || !target) throw new Error('usage: node build.mjs <csv or csv.zst> <output folder>');
const LOW = 400, HIGH = 2800, STEP = 50, PER_STEP = Number(process.env.PER_STEP ?? 2100), PER_FILE = 1000;

// A fixed random sequence (mulberry32), so that a rebuild gives the same puzzles.
let seed = 20261226;
const random = () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};

const steps = Array.from({ length: (HIGH - LOW) / STEP }, () => ({ seen: 0, kept: [] }));

// Lichess packs with pzstd: many frames, each after a small marker that holds the frame's size. Node's stream stops at the
// first marker, so the frames are unpacked one by one.
const MARKER = 0x184d2a50;
function* frames(path) {
  const file = openSync(path), end = fstatSync(file).size, head = Buffer.alloc(12);
  try {
    for (let at = 0; at < end; ) {
      if (readSync(file, head, 0, 12, at) !== 12 || head.readUInt32LE(0) !== MARKER || head.readUInt32LE(4) !== 4)
        throw new Error(`no pzstd marker at byte ${at}`);
      const frame = Buffer.alloc(head.readUInt32LE(8));
      if (readSync(file, frame, 0, frame.length, at + 12) !== frame.length) throw new Error('the file is cut off');
      yield zstdDecompressSync(frame);
      at += 12 + frame.length;
    }
  } finally {
    closeSync(file);
  }
}
function packedByPzstd(path) {
  const file = openSync(path), head = Buffer.alloc(4);
  readSync(file, head, 0, 4, 0);
  closeSync(file);
  return head.readUInt32LE(0) === MARKER;
}
const input = !source.endsWith('.zst') ? createReadStream(source)
  : packedByPzstd(source) ? Readable.from(frames(source))
  : createReadStream(source).pipe(createZstdDecompress());
const lines = createInterface({ input, crlfDelay: Infinity });
let read = 0, header;
for await (const line of lines) {
  if (!header) {
    header = line;
    if (!line.startsWith('PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes')) throw new Error(`unknown columns: ${line}`);
    continue;
  }
  read++;
  const [id, fen, moves, rating, deviation, popularity, plays, themes] = line.split(',');
  const r = Number(rating);
  if (!(r >= LOW && r < HIGH) || Number(deviation) > 95 || Number(popularity) < 88 || Number(plays) < 300) continue;
  const n = moves.split(' ').length;
  if (n < 2 || n % 2 || n > 14) continue;
  const s = steps[Math.floor((r - LOW) / STEP)];
  // Reservoir sampling: every good puzzle has the same chance.
  s.seen++;
  const at = s.kept.length < PER_STEP ? s.kept.length : Math.floor(random() * s.seen);
  if (at < PER_STEP) s.kept[at] = { r, id, text: [id, fen, moves, r, themes].join(',') };
}
const all = steps.flatMap((s) => s.kept).sort((a, b) => a.r - b.r || (a.id < b.id ? -1 : 1));
if (!all.length) throw new Error('no puzzle passed the filter');
mkdirSync(target, { recursive: true });
for (const f of readdirSync(target)) if (/^(\d+\.gz|index\.json)$/.test(f)) rmSync(join(target, f));
const files = [];
let bytes = 0;
for (let i = 0; i < all.length; i += PER_FILE) {
  const data = gzipSync(all.slice(i, i + PER_FILE).map((p) => p.text).join('\n'), { level: 9 });
  bytes += data.length;
  writeFileSync(join(target, `${files.length}.gz`), data);
  files.push(all[i].r);
}
writeFileSync(join(target, 'index.json'), JSON.stringify({ files, count: all.length }));
console.log(`read ${read}, good ${steps.reduce((n, s) => n + s.seen, 0)}, kept ${all.length} in ${files.length} files, ${(bytes / 1048576).toFixed(1)} MB`);
console.log('per rating step:', steps.map((s, i) => `${LOW + i * STEP}:${s.kept.length}`).join(' '));
