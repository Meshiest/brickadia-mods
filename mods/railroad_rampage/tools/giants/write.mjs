// Writes the Boiler Baron's prefab, server/giants/models.luau, and the zones and props of the giants' fights.
// Usage: node write.mjs <brs-js folder> <railroad_rampage mod folder>
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import * as G from './baron.mjs';
const [libDir, mod] = process.argv.slice(2);
if (!libDir || !mod) {
	console.error('usage: node write.mjs <brs-js folder> <mod folder>');
	process.exit(1);
}
const { World } = await import(pathToFileURL(resolve(libDir, 'dist/dist.mjs')).href);
const style = 'octo';
// The turn of a wedge along each axis, by the corner that it leaves open: toward the next axis, and the one after that.
const WEDGE = [{ '-1,1': 0, '-1,-1': 1, '1,-1': 2, '1,1': 3 }, ...[1, 2].map(() => ({ '1,1': 0, '-1,1': 1, '-1,-1': 2, '1,-1': 3 }))];
const NONE = { player: false, weapon: false, interaction: false, physics: false };
// What turns: a motor on one part, where it is, its axis, and the part that hangs from it. The part with the motor is carried by
// physics, since a motor stops when its part gets a new position.
const SPINS = {
	baron: [['right hand', 'claw', [235, 0, 0], 0]],
};
// Physics needs one brick that it can touch in each grid. These are where nothing else is.
const CORES = { claw: [60, 0, 0], 'right hand': [120, 0, 60], 'left hand': [120, 0, 60] };
const MAIN = { baron: 'body' };
mkdirSync(join(mod, 'assets/prefabs'), { recursive: true });
let lua = '--!strict\n-- Written by tools/giants/write.mjs: the parts of each giant in the order of their grids, with how many bricks each has, and what turns.\nreturn {\n';
for (const [name, build] of Object.entries(G)) {
	const parts = build(style), w = new World(), order = [MAIN[name], ...Object.keys(parts).filter(n => n !== MAIN[name])], counts = {}, assets = [];
	const asset = n => { const i = assets.findIndex(a => a.name === n); return i >= 0 ? i : assets.push({ type: 'BrickAudioDescriptor', name: n }) - 1; };
	const hidden = (grid, position, o = {}) => w.addBrick({ asset: 'PB_DefaultMicroBrick', size: [1, 1, 1], position, color: [24, 25, 27], visibility: false, indestructible: true, collision: NONE, ...o }, grid);
	const joint = (asset, type, data, direction) => ({ asset, direction, components: [{ type, data }] });
	for (const n of order) {
		const p = parts[n].check(), grid = n === order[0] ? undefined : w.addBrickGrid({ location: { X: 0, Y: 0, Z: 0 } });
		for (const b of p.list) {
			const half = b.lo.map((v, k) => (b.hi[k] - v) / 2), position = b.lo.map((v, k) => (b.hi[k] + v) / 2), base = { position, color: b.color, material: b.mat ?? 'BMC_Plastic', indestructible: true, collision: name === 'baron' ? { ...NONE, weapon: true } : NONE };
			if (b.kind === 'pole' || b.kind === 'octo') { const [r, h] = b.axis === 2 ? [half[0], half[2]] : [half[2], half[b.axis]]; w.addBrick({ ...base, asset: b.kind === 'octo' ? 'PB_DefaultOcto' : 'PB_DefaultPole', size: [r, r, h], direction: [0, 2, 4][b.axis] }, grid); }
			else if (b.kind === 'wedge') { const [u, v] = [(b.axis + 1) % 3, (b.axis + 2) % 3]; w.addBrick({ ...base, asset: 'PB_DefaultMicroWedge', size: [half[u], half[v], half[b.axis]], direction: b.axis * 2, rotation: WEDGE[b.axis][`${b.open}`] }, grid); }
			else if (b.kind === 'ramp') w.addBrick({ ...base, asset: 'PB_DefaultMicroRamp', size: b.turn % 2 ? [half[1], half[0], half[2]] : half, rotation: b.turn }, grid);
			else if (b.up === 2) w.addBrick({ ...base, asset: b.studs ? 'PB_DefaultBrick' : 'PB_DefaultMicroBrick', size: half }, grid);
			else w.addBrick({ ...base, asset: 'PB_DefaultBrick', size: [half[2], half[1 - b.up], half[b.up]], direction: b.up * 2 + (b.sign > 0 ? 0 : 1) }, grid);
		}
		counts[n] = p.list.length + 1;
		let at = CORES[n];
		if (!at) { const spots = []; for (let x = -210; x <= 210; x += 15) for (let y = -210; y <= 210; y += 15) for (let z = -210; z <= 210; z += 15) spots.push([x, y, z]); at = spots.sort((a, b) => Math.hypot(...a) - Math.hypot(...b)).find(s => !p.list.some(b => [0, 1, 2].every(k => b.lo[k] < s[k] + 1 && b.hi[k] > s[k] - 1))); }
		if (p.list.some(b => [0, 1, 2].every(k => b.lo[k] < at[k] + 1 && b.hi[k] > at[k] - 1))) throw new Error(`${name} ${n}: a brick is where its hidden one goes`);
		hidden(grid, at, { collision: { ...NONE, physics: true } });
		// the Baron's whistle: a chord, with one hidden speaker for each note
		if (name === 'baron' && n === 'body') for (const [i, [wave, hz, volume]] of [['Triangle', 587, 0.3], ['Triangle', 740, 0.26], ['Sine', 880, 0.3], ['Triangle', 1109, 0.12]].entries()) {
			const speaker = { AudioDescriptor: asset(`BA_Synth_Basic_${wave}`), bEnabled: false, VolumeMultiplier: volume, PitchMultiplier: hz / 440, FadeInTime: 0.12, FadeOutTime: 0.35, InnerRadius: 1500, MaxDistance: 9000 };
			hidden(grid, [0, 0, 956 + i * 2], { collision: false, components: [{ type: 'Component_AudioEmitter', data: speaker }] }); counts[n]++;
		}
		// in front of the lens, or that would be in its way
		if (name === 'baron' && n === 'lamp') { hidden(grid, [20, 0, 0], { collision: false, components: [{ type: 'Component_SpotLight', data: { Rotation: { Pitch: 0, Yaw: 0, Roll: 0 }, InnerConeAngle: 5, OuterConeAngle: 9, bEnabled: true, Brightness: 1300, Radius: 3500, Color: { R: 255, G: 150, B: 30, A: 255 }, bUseBrickColor: false, bCastShadows: true } }] }); counts[n]++; }
		for (const s of SPINS[name]) if (s[0] === n) { hidden(grid, s[2], joint('B_Joint_Motor_Micro', 'Component_Internal_Motor', { Speed: 0, Power: 1000, Damping: 0 }, s[3])); counts[n]++; }
	}
	for (const [on] of SPINS[name]) { const c = `${on} carrier`, grid = w.addBrickGrid({ location: { X: 0, Y: 0, Z: 0 } }); hidden(grid, [0, 0, 0], joint('B_Joint_Ball_Rigid_Micro', 'BrickComponentType_Internal_Joint_Ball_Rigid', { InterpMode: 2, SmoothTime: 0.05 })); hidden(grid, [0, 0, 3], { collision: { ...NONE, physics: true } }); order.push(c); counts[c] = 2; }
	w.makePrefab(); writeFileSync(join(mod, `assets/prefabs/giant_${name}.brz`), w.toBrz({ externalAssets: assets, bundle: { name: 'Giant ' + name } }));
	lua += `\t${name} = {\n\t\tparts = {\n${order.map(n => `\t\t\t{ name = "${n}", bricks = ${counts[n]} },\n`).join('')}\t\t},\n\t\tspins = {\n${SPINS[name].map(([on, part, at, , off]) => `\t\t\t{ on = "${on}", part = "${part}", at = Vector3(${(off ?? at).join(', ')}) },\n`).join('')}\t\t},\n\t},\n`;
	console.log(style, name, order.length, 'grids,', Object.values(counts).reduce((a, b) => a + b), 'bricks');
}
writeFileSync(join(mod, 'server/giants/models.luau'), lua + '}\n');
// The zones that show where something will hit, and what the Baron throws and puffs out.
const RED = [255, 0, 0], B = 'PB_DefaultMicroBrick', O = 'PB_DefaultOcto', HOLO = 'BMC_Hologram';
// One brick for each zone, which goes deep, so that rough ground doesn't hide it.
const DEEP = 60, HIGH = 24, half = (DEEP + HIGH) / 2;
const round = r => [['PB_DefaultPole', 0, 0, HIGH - half, [r, r, half], RED, HOLO]];
const square = (x, y) => [[B, 0, 0, HIGH - half, [x, y, half], RED, HOLO]];
const GLOWS = 'BMC_Glow';
const PROPS = {
	zone_step: round(190), zone_leap: round(300), zone_stomp: round(240), zone_coal: round(130), zone_hammer: square(360, 95), zone_sweep: square(260, 500),
	giant_coal: [[O, 0, 0, 0, [20, 20, 16], [24, 25, 27]], [B, 0, 0, 22, [12, 12, 6], [255, 120, 30], GLOWS], [B, 0, 0, -22, [12, 12, 6], [255, 120, 30], GLOWS], [B, 26, 0, 0, [6, 10, 10], [255, 190, 80], GLOWS], [B, -26, 0, 0, [6, 10, 10], [48, 50, 54]], [B, 0, 26, 0, [10, 6, 8], [255, 120, 30], GLOWS], [B, 0, -26, 0, [10, 6, 8], [48, 50, 54]]],
	giant_puff: [[O, 0, 0, 0, [30, 30, 18], [236, 238, 240]], [O, 0, 0, 26, [20, 20, 8], [250, 250, 250]], [B, 42, 0, 4, [12, 16, 12], [220, 224, 228]], [B, -42, 6, -4, [12, 18, 12], [228, 230, 234]], [B, 4, 42, 2, [16, 12, 10], [236, 238, 240]]],
};
for (const [name, bricks] of Object.entries(PROPS)) {
	const w = new World(), g = w.addBrickGrid({ location: { X: 0, Y: 0, Z: 0 } });
	for (const [asset, x, y, z, size, color, material] of bricks) w.addBrick({ asset, size, position: [x, y, z], color, ...(material ? { material, material_intensity: 1 } : {}), collision: false, indestructible: true }, g);
	w.makePrefab(); writeFileSync(join(mod, `assets/prefabs/${name}.brz`), w.toBrz({ bundle: { name } }));
}
