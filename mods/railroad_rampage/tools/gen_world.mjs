// Writes a canyon world that needs railroad_rampage and has its game mode, ready to host.
// Its gallery info (id, version, tags, author, and description) comes from this repo's worlds folder. After
// publishing the world, copy it there from the game, or the next one goes out as a new world.
// Usage: node gen_world.mjs <brs-js folder> <railroad_rampage mod folder> <out.brdb>
import { existsSync, readFileSync, readdirSync, rmSync, statSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [libDir, modDir, out] = process.argv.slice(2);
if (!libDir || !out) {
	console.error('usage: node gen_world.mjs <brs-js folder> <mod folder> <out.brdb>');
	process.exit(1);
}
const { Brdb, World, EnvironmentPreset, bundleDependency, brdb } = await import(
	pathToFileURL(resolve(libDir, 'dist/dist.mjs')).href
);
const dep = bundleDependency ?? brdb.bundleDependency;
const mod = JSON.parse(readFileSync(join(modDir, 'bundle.json'), 'utf8'));
// read before the old file goes: it can be the same one
const published = join(import.meta.dirname, '../../../worlds/railroad_rampage.brdb');
let gallery = {};
if (existsSync(published)) {
	const old = await Brdb.open(published);
	gallery = JSON.parse(new TextDecoder().decode(old.readFile('bundle.json')));
	old.close();
}
rmSync(out, { force: true });
const w = new World();
// far below the route, so the world isn't empty when it is saved
w.addBrick({ position: [0, 0, -20000], size: [5, 5, 6], visibility: false });
// starts in the late morning, when the sun reaches the canyon floors. The lengths are in minutes. There is
// water under the floors: see WATER in server/canyon.luau
w.environmentPreset = new (EnvironmentPreset ?? brdb.EnvironmentPreset)();
w.environmentPreset.setGroup('Sky', {
	TimeOfDay: 11.5,
	AnimateTimeOfDay: true,
	DayLength: 5,
	NightLength: 1,
});
w.environmentPreset.setGroup('Water', { waterHeight: 1470 });
// a world keeps its own copy of the game mode
const tree = dir =>
	readdirSync(dir).map(name => {
		const path = join(dir, name);
		return statSync(path).isDirectory()
			? [name, { type: 'folder', children: tree(path) }]
			: [name, { type: 'file', content: new Uint8Array(readFileSync(path)) }];
	});
// and of the terrain scripts, by their names without .luau
const scripts = join(modDir, 'assets/terrain');
const modules = [...readdirSync(join(scripts, 'biomes')).map(f => `biomes/${f.slice(0, -5)}`), 'world'];
const terrain = {
	type: 'folder',
	children: [
		['Scripts', {
			type: 'folder',
			children: [
				...tree(scripts),
				['Index.json', { type: 'file', content: new TextEncoder().encode(JSON.stringify({ Modules: modules })) }],
			],
		}],
	],
};
const db = await Brdb.openOrCreate(out);
// the ids of the mods that are in the gallery
const ids = new Map(
	[...(gallery.dependencies ?? []), ...mod.dependencies]
		.filter(d => !/^[0-]*$/.test(d.id ?? ''))
		.map(d => [d.modId, d.id])
);
ids.set(mod.modId, mod.id);
const needs = [...mod.dependencies.map(d => dep(d.modId, d.version)), dep(mod.modId, `>=${mod.version}`)];
const options = {
	environment: 'Wilds',
	// the picture in the list of worlds
	screenshot: new Uint8Array(readFileSync(join(modDir, 'screenshot.jpg'))),
	bundle: {
		name: mod.name,
		description: mod.description,
		...gallery,
		dependencies: needs.map(d => ({ ...d, id: ids.get(d.modId) ?? d.id })),
	},
};
const files = w.toPendingFs(options);
const world0 = files.find(([name]) => name === 'World')[1].children.find(([name]) => name === '0')[1];
world0.children.push(['Terrain', terrain]);
db.writePending('Railroad Rampage', [
	...files,
	['gamemode', { type: 'folder', children: tree(join(modDir, 'gamemode')) }],
]);
db.close();
console.log('wrote', out);
