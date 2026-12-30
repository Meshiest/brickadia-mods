// Writes the Rim Crawler's prefab. Sizes are half sizes in grid units: 10 is a stud, 4 a plate.
// Usage: node crawler.mjs <brs-js folder> <assets/prefabs folder>
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [libDir, outDir] = process.argv.slice(2);
if (!libDir || !outDir) {
	console.error('usage: node crawler.mjs <brs-js folder> <output folder>');
	process.exit(1);
}
const { World } = await import(pathToFileURL(resolve(libDir, 'dist/dist.mjs')).href);
const BALL = 'BrickComponentType_Internal_Joint_Ball_Rigid';
mkdirSync(outDir, { recursive: true });

const DARK = [44, 47, 54];
// Limbs don't touch the ground or each other: the script puts them where they go.
const LIMB = { player: true, weapon: true, interaction: true, physics: false };

class Robot {
	constructor(material) {
		this.material = material;
		this.w = new World();
		this.boxes = new Map();
	}
	// The game leaves out a brick that overlaps another in its grid, so refuse to write one.
	keep(grid, at, half) {
		if (![...at, ...half].every(Number.isInteger)) throw new Error(`a brick at ${at} isn't on whole units`);
		const list = this.boxes.get(grid) ?? [];
		if (list.some(b => [0, 1, 2].every(k => Math.abs(b.at[k] - at[k]) < b.half[k] + half[k])))
			throw new Error(`a brick at ${at} overlaps another`);
		this.boxes.set(grid, [...list, { at, half }]);
	}
	box(grid, at, half, color, o = {}) {
		this.keep(grid, at, half);
		const exact = half[0] % 5 === 0 && half[1] % 5 === 0 && half[2] % 2 === 0;
		return this.w.addBrick(
			{
				asset: o.asset ?? (exact ? 'PB_DefaultTile' : 'PB_DefaultMicroBrick'),
				size: o.asset?.startsWith('B_') ? undefined : half,
				position: at,
				color,
				material: o.material ?? this.material,
				indestructible: true,
				rotation: o.rotation,
				visibility: o.visibility,
				collision: o.collision ?? LIMB,
				components: o.components,
			},
			grid
		);
	}
	// a cylinder along an axis; half is half its length
	roll(grid, axis, at, r, half, color, material = this.material) {
		this.keep(grid, at, { x: [half, r, r], y: [r, half, r], z: [r, r, half] }[axis]);
		this.w.addBrick(
			{
				asset: 'PB_DefaultPole',
				size: [r, r, half],
				position: at,
				color,
				material,
				indestructible: true,
				direction: { x: 0, y: 2, z: 4 }[axis],
				collision: LIMB,
			},
			grid
		);
	}
	// A grid without any brick that physics can touch collides with all that is around its bricks instead.
	// So each has a hidden one, where nothing gets to it.
	core(grid, at) {
		this.box(grid, at, [1, 1, 1], DARK, {
			visibility: false,
			collision: { player: false, weapon: false, interaction: false, physics: true },
		});
	}
	// A ball joint at a point of a grid, and the new grid that turns about it.
	ball(grid, at, world, smooth) {
		const joint = this.box(grid, at, [1, 1, 1], DARK, {
			asset: 'B_Joint_Ball_Rigid_Micro',
			visibility: false,
			collision: false,
			components: [
				{
					type: BALL,
					data: { SmoothTime: smooth, InterpMode: 2 },
				},
			],
		});
		const part = this.w.addBrickGrid({ location: { X: world[0], Y: world[1], Z: world[2] } });
		this.w.addJoint(joint, part);
		this.joint = joint;
		return part;
	}
}

const save = (robot, file, name) => {
	robot.w.makePrefab();
	const bytes = robot.w.toBrz({ bundle: { name } });
	writeFileSync(join(outDir, file), bytes);
	console.log(`${file} ${bytes.length}`);
};

// The crawler: a boiler with a coal tender on six long legs. Its measures are also in server/giants/crawler_shape.luau: change both.
const BIG_THIGH = 290;
const BIG_SHIN = 380;
const BIG_HIPS = [[120, 110], [35, 110], [-55, 110], [120, -110], [35, -110], [-55, -110]];
const [BLACK, IRON, GUN, RAIL] = [[24, 25, 27], [48, 50, 54], [66, 69, 74], [122, 125, 130]];
const [OXIDE, BRASS, CREAM] = [[112, 40, 30], [184, 140, 62], [214, 206, 186]];
const [FIRE, HOT, RED] = [[255, 120, 30], [255, 190, 80], [255, 48, 30]];
const GLOW = 'BMC_Glow';
const glow = { material: GLOW };
// how high the middle of the boiler is
const MID = 60;

const c = new Robot('BMC_Metallic');
c.core(undefined, [0, 0, 2]);
const hull = c.ball(undefined, [0, 0, 0], [0, 0, 1], 0.05);
// the boiler from back to front, with brass rings around it
let x = -120;
for (const [length, r, color, material] of [
	[12, 92, OXIDE], [14, 98, BRASS], [76, 92, OXIDE], [14, 98, BRASS], [76, 92, OXIDE], [14, 98, BRASS],
	[66, 92, OXIDE], [14, 98, BRASS], [12, 92, OXIDE], [24, 80, GUN], [8, 66, FIRE, GLOW], [6, 40, HOT, GLOW],
]) {
	c.roll(hull, 'x', [x + length / 2, 0, MID], r, length / 2, color, material);
	x += length;
}
// bars before the fire
for (let i = -3; i <= 3; i++)
	c.box(hull, [x + 4, i * 19, MID], [4, 4, Math.round(Math.sqrt(4900 - i * i * 361))], BLACK);
// the tender with its coal, some of which glows
c.box(hull, [-125, 0, MID - 20], [5, 70, 50], GUN);
c.box(hull, [-215, 0, MID - 50], [85, 84, 56], IRON);
c.box(hull, [-215, 0, MID + 13], [78, 76, 7], BLACK);
for (const side of [-1, 1]) c.box(hull, [-215, side * 88, MID - 50], [70, 4, 6], BRASS);
for (let i = 0; i < 15; i++) {
	const high = 6 + ((i * 5) % 9);
	c.box(hull, [-275 + (i % 5) * 30, -46 + Math.floor(i / 5) * 46 + ((i * 7) % 11), MID + 20 + high],
		[13, 15, high], i % 4 ? BLACK : FIRE, i % 4 ? {} : glow);
}
c.core(hull, [20, 0, MID + 100]);
BIG_HIPS.forEach(([hx, hy]) => {
	const side = Math.sign(hy);
	// what holds the hip
	c.box(hull, [hx, side * 100, 50], [22, 8, 22], GUN);
	const thigh = c.ball(hull, [hx, hy, 50], [hx, hy, 51], 0.05);
	const limb = (grid, r, length, end, color) => {
		c.roll(grid, 'y', [0, 0, 0], Math.round(r * 1.35), r, GUN);
		for (const s of [-1, 1]) {
			c.roll(grid, 'y', [0, s * (r + 4), 0], Math.round(r * 0.7), 4, BRASS);
			// a piston on each side
			const out = s * (r + 8);
			const [thick, thin] = [Math.round(length * 0.14), Math.round(length * 0.15)];
			c.roll(grid, 'x', [2 * thick, out, 0], 8, thick, RAIL);
			c.roll(grid, 'x', [3 * thick + thin, out, 0], 5, thin, CREAM);
		}
		c.core(grid, [0, 0, r * 2]);
		const from = Math.round(r * 1.35) + 1;
		const half = Math.floor((length - end - from) / 2);
		c.box(grid, [from + half, 0, 0], [half, r, r], color);
		// plates in a row, which can break off one by one
		const plate = Math.floor((half * 0.7) / 3);
		for (const n of [-1, 0, 1]) {
			c.box(grid, [from + half + n * plate * 2, 0, r + 3], [plate, r / 2, 3], BRASS);
		}
	};
	limb(thigh, 24, BIG_THIGH, 32, OXIDE);
	const shin = c.ball(thigh, [BIG_THIGH, 0, 0], [hx + BIG_THIGH, hy, 52], 0.05);
	limb(shin, 20, BIG_SHIN, 62, IRON);
	c.box(shin, [BIG_SHIN - 40, 0, 0], [22, 10, 10], GUN);
	c.box(shin, [BIG_SHIN - 10, 0, 0], [8, 5, 5], FIRE, glow);
});
// The chimneys and the lamps would overlap the boiler, so they have a grid of their own.
const trim = c.ball(hull, [-55, 0, MID + 101], [-55, 0, MID + 102], 0.05);
c.core(trim, [0, 0, 10]);
for (const side of [-1, 1]) {
	c.roll(trim, 'z', [0, side * 46, 20], 18, 50, GUN);
	c.roll(trim, 'z', [0, side * 46, 79], 26, 9, BRASS);
	for (const [y, z, r] of [[42, 88, 20], [74, 44, 13]]) {
		c.roll(trim, 'x', [251, side * y, z - 102], r + 5, 14, IRON);
		c.roll(trim, 'x', [268, side * y, z - 102], r, 3, RED, GLOW);
	}
}
// the gun, which can turn
const gun = c.ball(hull, [80, 0, MID + 101], [80, 0, MID + 102], 0.05);
c.core(gun, [-50, 0, 32]);
c.roll(gun, 'z', [0, 0, -1], 40, 13, GUN);
c.box(gun, [0, 0, 30], [44, 26, 18], RAIL);
for (const [y, z] of [[15, 0], [8, 13], [-8, 13], [-15, 0], [-8, -13], [8, -13]])
	c.roll(gun, 'x', [104, y, 30 + z], 6, 60, IRON);
c.roll(gun, 'x', [169, 0, 30], 26, 5, BRASS);
// a line that shows where it aims, for scripts to turn on
c.box(gun, [1075, 0, 30], [900, 4, 4], RED, { ...glow, visibility: false, collision: false });
// the jaws, which open to the sides
for (const side of [-1, 1]) {
	const jaw = c.ball(hull, [190, side * 94, MID - 45], [190, side * 94, MID - 44], 0.1);
	c.core(jaw, [0, 0, 24]);
	c.roll(jaw, 'z', [0, 0, 0], 20, 16, GUN);
	c.box(jaw, [60, 0, 0], [40, 13, 11], IRON);
	c.box(jaw, [118, -side * 12, 0], [18, 14, 10], RAIL);
	c.box(jaw, [150, -side * 32, 0], [14, 14, 9], RAIL);
	c.box(jaw, [174, -side * 54, 0], [10, 14, 7], FIRE, glow);
}
save(c, 'giant_crawler.brz', 'IK Crawler');
