// Writes the railroad_rampage prefabs. Sizes are half sizes in grid units: 10 is a stud, 4 a
// plate. Every prefab's origin is the bottom center of its footprint.
// Usage: node gen_assets.mjs <brs-js folder> <assets/prefabs folder>
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { C, Prefab, interact, marker, nameTag } from './prefab.mjs';
import { WAGONS, buildCrate, buildWagon } from './wagons.mjs';

const [libDir, outDir] = process.argv.slice(2);
if (!libDir || !outDir) {
	console.error('usage: node gen_assets.mjs <brs-js folder> <output folder>');
	process.exit(1);
}
const { World } = await import(pathToFileURL(resolve(libDir, 'dist/dist.mjs')).href);
mkdirSync(outDir, { recursive: true });

const out = {};
const def = (name, build) => {
	const p = new Prefab(World);
	build(p);
	const bytes = p.bytes(name);
	writeFileSync(join(outDir, `${name}.brz`), bytes);
	out[name] = bytes.length;
};

// Trees. Each hit takes the top off, so nothing may hang from what is above it.
def('tree_oak', p =>
	p
		.pole(0, 0, 0, 10, 60, C.bark)
		.octo(0, 0, 60, 45, 28, C.leafDark)
		.dome(0, 0, 88, [44, 40, 40, 44], 44, [C.leaf, C.leafDark, C.leaf, C.leaf])
		.dome(30, 10, 34, 18, 24, C.leaf)
);
def('tree_oak_b', p =>
	p
		.pole(0, 0, 0, 10, 76, C.bark)
		.dome(-32, -8, 44, 20, 28, C.leaf)
		.octo(0, 0, 76, 35, 20, C.leaf)
		.dome(0, 0, 96, [34, 44, 44, 30], 52, [C.leaf, C.leaf, C.leafDark, C.leaf])
);
def('tree_pine', p =>
	p
		.pole(0, 0, 0, 10, 28, C.bark)
		.taper(0, 0, 28, 50, 20, 40, C.leafDark)
		.taper(0, 0, 68, 38, 14, 36, C.leafDark)
		.cone(0, 0, 104, 28, 52, C.leaf)
);
def('tree_pine_b', p =>
	p
		.pole(0, 0, 0, 10, 24, C.bark)
		.taper(0, 0, 24, 42, 14, 44, C.leafDark)
		.cone(0, 0, 68, 32, 56, C.leaf)
);
def('tree_birch', p =>
	p
		.pole(0, 0, 0, 5, 26, C.barkPale)
		.pole(0, 0, 26, 5, 4, C.char)
		.pole(0, 0, 30, 5, 22, C.barkPale)
		.pole(0, 0, 52, 5, 4, C.char)
		.pole(0, 0, 56, 5, 14, C.barkPale)
		.octo(0, 0, 70, 30, 24, C.leafAmber)
		.dome(0, 0, 94, [30, 26, 26, 30], 36, [C.leafGold, C.leafAmber, C.leafGold, C.leafAmber])
);
def('tree_cactus', p =>
	p
		.octo(0, 0, 0, 15, 88, C.cactus)
		.dome(0, 0, 88, 14, 14, C.cactus)
		.box(25, 0, 32, 10, 5, 6, C.cactus)
		.octo(45, 0, 32, 10, 40, C.cactus)
		.dome(45, 0, 72, 10, 10, C.cactus)
		.box(0, -25, 48, 5, 10, 6, C.cactus)
		.octo(0, -45, 48, 10, 28, C.cactus)
		.dome(0, -45, 76, 10, 10, C.cactus)
);
def('tree_dead', p =>
	p
		.octo(0, 0, 0, 10, 66, C.char)
		.octo(0, 0, 66, 5, 40, C.char)
		.cone(0, 0, 106, 4, 30, C.char)
		.box(25, 0, 44, 15, 5, 4, C.char)
		.cone(35, 0, 52, 4, 36, C.char)
		.box(0, -20, 72, 5, 15, 4, C.char)
		.cone(0, -30, 80, 4, 28, C.char)
);
const JUNGLE = [[44, 122, 52], [30, 94, 44], [70, 150, 60]];
def('tree_jungle', p =>
	p
		.pole(0, 0, 0, 10, 100, C.bark)
		.dome(-28, 10, 40, 16, 20, JUNGLE[2])
		.octo(0, 0, 100, 55, 16, JUNGLE[1])
		.dome(0, 0, 116, [50, 44, 46, 52], 30, [JUNGLE[0], JUNGLE[1], JUNGLE[0], JUNGLE[2]])
);
def('tree_bamboo', p => {
	[[0, 0, 5], [25, 10, 4], [-20, 20, 4], [10, -30, 3], [-25, -20, 3]].forEach(([x, y, n]) => {
		for (let i = 0; i < n; i++) p.pole(x, y, i * 28, 5, 28, i % 2 ? [122, 160, 66] : [142, 178, 80]);
		p.dome(x, y, n * 28, 10, 16, JUNGLE[2]);
	});
});
const MAPLE = [[204, 84, 30], [226, 140, 40], [176, 56, 30]];
def('tree_maple', p =>
	p
		.pole(0, 0, 0, 10, 56, C.bark)
		.octo(0, 0, 56, 45, 26, MAPLE[2])
		.dome(0, 0, 82, [44, 40, 42, 44], 46, [MAPLE[0], MAPLE[1], MAPLE[0], MAPLE[2]])
);
def('tree_maple_b', p =>
	p
		.pole(0, 0, 0, 10, 70, C.bark)
		.dome(28, 10, 38, 18, 24, MAPLE[1])
		.octo(0, 0, 70, 40, 20, MAPLE[0])
		.dome(0, 0, 90, [36, 40, 40, 34], 48, [MAPLE[1], MAPLE[0], MAPLE[1], MAPLE[2]])
);
const ACACIA = [[132, 148, 58], [108, 126, 48]];
def('tree_acacia', p =>
	p
		.pole(0, 0, 0, 10, 76, C.bark)
		.octo(0, 0, 76, 65, 12, ACACIA[1])
		.octo(0, 0, 88, 50, 10, ACACIA[0])
);
def('tree_acacia_b', p =>
	p
		.pole(0, 0, 0, 10, 60, C.bark)
		.octo(0, 0, 60, 50, 10, ACACIA[1])
		.pole(0, 0, 70, 10, 26, C.bark)
		.octo(0, 0, 96, 60, 12, ACACIA[0])
);
def('tree_violet', p =>
	p
		.pole(0, 0, 0, 10, 58, C.barkPale)
		.octo(0, 0, 58, 40, 22, [112, 74, 168])
		.dome(0, 0, 80, [38, 34, 36, 40], 50, [[158, 108, 216], [130, 84, 190], [158, 108, 216], [186, 140, 236]])
);

const WILLOW = [[92, 134, 72], [70, 108, 60], [112, 152, 84]];
def('tree_willow', p =>
	p
		.pole(0, 0, 0, 10, 46, C.bark)
		.taper(0, 0, 46, 50, 40, 30, WILLOW[1])
		.dome(0, 0, 76, [40, 36, 38, 40], 34, [WILLOW[0], WILLOW[2], WILLOW[0], WILLOW[1]])
);
const SWAMP = [[74, 104, 56], [58, 86, 48], [92, 122, 66]];
def('tree_mangrove', p => {
	p.pole(0, 0, 0, 10, 70, [92, 74, 56]);
	// roots like stilts
	for (const [i, [a, b]] of [[1, 0], [0, 1], [-1, 0], [0, -1]].entries())
		p.shape('PB_DefaultMicroRamp', 24 * a, 24 * b, 0, a ? 14 : 5, a ? 5 : 14, 16, [92, 74, 56], i);
	p.octo(0, 0, 70, 50, 18, SWAMP[1]).dome(0, 0, 88, [44, 48, 40, 46], 26, [SWAMP[0], SWAMP[1], SWAMP[2], SWAMP[0]]);
});
const CHERRY = [[240, 172, 196], [222, 140, 172], [250, 198, 214]];
const CHERRY_BARK = [88, 62, 56];
def('tree_cherry', p =>
	p
		.pole(0, 0, 0, 10, 54, CHERRY_BARK)
		.octo(0, 0, 54, 50, 24, CHERRY[1])
		.dome(0, 0, 78, [46, 42, 44, 48], 40, [CHERRY[0], CHERRY[2], CHERRY[0], CHERRY[1]])
);
def('tree_cherry_b', p =>
	p
		.pole(0, 0, 0, 10, 72, CHERRY_BARK)
		.dome(-28, 8, 38, 18, 24, CHERRY[2])
		.octo(0, 0, 72, 40, 20, CHERRY[0])
		.dome(0, 0, 92, [36, 40, 38, 32], 40, [CHERRY[2], CHERRY[0], CHERRY[1], CHERRY[0]])
);
const PALM = [[84, 152, 62], [62, 126, 54]];
const PALM_BARK = [[154, 122, 82], [136, 106, 70]];
const palm = (p, lean, tall) => {
	const x = [0, lean, 2 * lean];
	x.forEach((at, i) => p.pole(at, 0, i * tall, 10, tall, PALM_BARK[i % 2]));
	const [cx, top] = [x[2], 3 * tall];
	p.octo(cx, 0, top, 10, 20, PALM[1]);
	// two rows of leaves that droop to all sides
	for (const [i, [a, b]] of [[1, 0], [0, 1], [-1, 0], [0, -1]].entries()) {
		p.shape('PB_DefaultMicroRamp', cx + 36 * a, 36 * b, top, a ? 26 : 9, a ? 9 : 26, 10, PALM[1], i);
		p.shape('PB_DefaultMicroWedgeCorner', cx + 24 * (a - b), 24 * (a + b), top + 6, 14, 14, 7, PALM[0], i);
	}
	p.cone(cx, 0, top + 20, 10, 12, PALM[0]);
};
def('tree_palm', p => palm(p, 4, 38));
def('tree_palm_b', p => palm(p, -3, 32));

// Rocks have a face of ore and shards of it at the foot, so players can tell them from
// boulders.
const rock = (name, body, dark) => {
	def(name, p =>
		p
			.octo(0, 0, 0, 40, 20, dark)
			.octo(-5, 2, 20, 35, 18, body)
			.dome(-4, 2, 38, [28, 24, 26, 30], 20, [body, C.ore, body, dark])
			.dome(34, -4, 20, [8, 14, 4, 10], 16, C.ore)
			.dome(-16, -46, 0, [16, 4, 12, 14], 24, [C.ore, C.ore, body, body])
			.cone(50, -20, 0, [8, 10, 6, 8], 22, C.ore)
	);
	def(`${name}_b`, p =>
		p
			.octo(-14, 0, 0, 30, 28, body)
			.dome(-14, 0, 28, [26, 30, 28, 24], 22, [C.ore, body, dark, body])
			.octo(36, 8, 0, 20, 18, dark)
			.dome(36, 8, 18, [14, 16, 16, 14], 14, [body, C.ore, body, C.ore])
			.dome(8, -46, 0, [16, 12, 14, 10], 22, C.ore)
	);
};
rock('rock_gray', C.stone, C.stoneDark);
rock('rock_sand', [196, 156, 104], [160, 118, 76]);
rock('rock_ice', [168, 200, 222], [118, 158, 190]);
rock('rock_ash', [78, 66, 70], [50, 44, 48]);
rock('rock_moss', [98, 116, 84], [70, 92, 62]);
rock('rock_crystal', [132, 108, 178], [84, 70, 122]);

// Boulders are pillars taller than a player can jump. Nothing breaks them.
const boulder = (name, a, b) => {
	def(name, p =>
		p
			.octo(0, 0, 0, 60, 60, a)
			.octo(-4, 3, 60, 50, 70, b)
			.octo(3, -4, 130, 40, 74, a)
			.dome(3, -4, 204, [38, 32, 36, 40], 26, b)
			.dome(72, 30, 0, [10, 26, 10, 20], 46, b)
			.dome(-30, -72, 0, [26, 10, 20, 10], 34, a)
	);
	def(`${name}_b`, p =>
		p
			.octo(-26, 8, 0, 45, 110, b)
			.octo(-22, 4, 110, 40, 96, a)
			.dome(-22, 4, 206, [36, 40, 34, 30], 30, b)
			.octo(49, -18, 0, 30, 128, a)
			.dome(49, -18, 128, [26, 22, 24, 26], 20, b)
	);
};
boulder('boulder_gray', C.stoneDark, C.stone);
boulder('boulder_sand', [150, 104, 66], [184, 138, 88]);
boulder('boulder_ice', [128, 170, 204], [188, 216, 232]);
boulder('boulder_ash', [40, 36, 40], [66, 56, 60]);
boulder('boulder_moss', [72, 84, 68], [82, 124, 66]);
boulder('boulder_crystal', [78, 64, 116], [150, 110, 212]);

// Cliffs fill their tile up to a hair, so nothing fits between those next to each other. Each quarter is a
// column of layers with a height of its own.
const wall = (name, colors) => {
	[
		[[250, 1], [306, 0], [272, 2], [330, 1]],
		[[318, 0], [262, 2], [340, 1], [286, 0]],
	].forEach((quarters, v) =>
		def(name + (v ? '_b' : ''), p => {
			quarters.forEach(([tall, first], q) => {
				const [x, y] = [q % 2 ? 39 : -39, q < 2 ? 39 : -39];
				const low = 90 + 14 * first;
				const mid = 80 + 10 * q;
				[low, mid, tall - low - mid].forEach((h, i) =>
					p.shape('PB_DefaultMicroBrick', x, y, i === 0 ? 0 : i === 1 ? low : low + mid, 39, 39, h / 2, colors[(first + i) % 3])
				);
				p.dome(x, y, tall, [26 + 4 * q, 34, 30, 36 - 4 * first], 18, colors[(first + 1) % 3]);
			});
		})
	);
};
wall('wall_gray', [C.stoneDark, C.stone, [102, 104, 110]]);
wall('wall_sand', [[160, 104, 66], [190, 134, 84], [146, 84, 56]]);
wall('wall_ice', [[140, 178, 208], [190, 216, 232], [160, 196, 220]]);
wall('wall_ash', [[44, 38, 44], [64, 56, 62], [54, 46, 52]]);
wall('wall_moss', [[84, 90, 82], [82, 124, 66], [100, 106, 96]]);
wall('wall_crystal', [[78, 64, 116], [110, 84, 160], [92, 76, 136]]);

// Things that lie around loose: players and shots go through them, and the ground holds them up.
const LOOSE = { collision: { player: false, weapon: false, interaction: true, physics: true } };

// What players carry, as the piles that lie on the ground.
def('wood', p =>
	p
		.box(0, -6, 0, 20, 5, 4, C.bark, { ...LOOSE, components: interact() })
		.box(0, 6, 0, 20, 5, 4, C.bark, { ...LOOSE, components: interact() })
		.box(0, 0, 8, 20, 5, 4, C.wood, { ...LOOSE, components: interact() })
);
def('ore', p =>
	p
		.box(-6, 0, 0, 5, 10, 6, C.stoneDark, { ...LOOSE, components: interact() })
		.box(6, 0, 0, 5, 10, 4, C.ore, { ...LOOSE, components: interact() })
		.box(-1, 0, 12, 5, 5, 4, C.ore, { ...LOOSE, components: interact() })
);
def('track', p =>
	p
		.box(0, 0, 0, 5, 25, 2, C.wood, { ...LOOSE, components: interact() })
		.box(0, -12, 4, 25, 2, 3, C.iron, { ...LOOSE, components: interact(), material: 'BMC_Metallic' })
		.box(0, 12, 4, 25, 2, 3, C.iron, { ...LOOSE, components: interact(), material: 'BMC_Metallic' })
);
// a stack of gold bars, with a light in the middle one that shines out between them
def('gold', p => {
	const use = { ...LOOSE, components: interact() };
	const bar = (y, z, ...components) =>
		p.box(0, y, z, 15, 5, 4, C.gold, { ...use, material: 'BMC_Metallic', components: [...use.components, ...components] });
	for (const y of [-12, 12]) bar(y, 0);
	bar(0, 0, {
		type: 'Component_PointLight',
		data: { bEnabled: true, Brightness: 20, Radius: 60, bUseBrickColor: false, Color: { R: 255, G: 170, B: 40, A: 255 } },
	});
	for (const y of [-6, 6]) bar(y, 8);
	bar(0, 16);
});

def('end_post', p =>
	marker(p, 0, 0, 330, 'flag', 255, 82, 82)
		.box(0, 0, 0, 10, 10, 4, C.black, { components: interact() })
		.box(0, 0, 8, 2, 2, 50, C.white, { components: interact() })
		.box(18, 0, 74, 16, 2, 16, C.red, { material: 'BMC_Glow', components: interact() })
		.box(0, 0, 108, 4, 4, 4, C.brass, { material: 'BMC_Metallic' })
);

// Lies under the rails, on a grid of its own. Players can walk on it, such as over a bridge, and
// everything else passes through.
def('sleeper', p =>
	p.shape('PB_DefaultMicroBrick', 0, 0, 0, 7, 46, 3, [112, 84, 58], 0, {
		collision: { player: true, weapon: false, interaction: false, physics: false },
	})
);

// Shows a player's next piece of track, and their name above it. It is an entity of its own, so that several
// can be in the same place. The server moves its far end, joins the rails, and colors them.
def('ghost', p => {
	for (const x of [0, 100])
		for (const y of [-34, 34])
			p.put({
				asset: 'B_RailMount',
				position: [x, y, 0],
				color: C.white,
				material: 'BMC_Hologram',
				indestructible: true,
				collision: false,
				components: [{ type: 'BrickComponentType_Internal_RailMount', data: { DetectionRange: 0 } }],
			});
	nameTag(p, 100, 0, 90, 12, true);
});

// All of what a stretch of bridge fills in: flat inside of the bright edge, and sloping off around it. The
// server colors it.
def('stretch', p => {
	const see = { material: 'BMC_Hologram', collision: false };
	const glow = { material: 'BMC_Glow', collision: false };
	p.shape('PB_DefaultMicroBrick', 0, 0, 0, 160, 160, 84, C.white, 0, see);
	for (const side of [-1, 1]) {
		p.shape('PB_DefaultMicroBrick', side * 190, 0, 24, 30, 140, 50, C.white, 0, see);
		p.shape('PB_DefaultMicroBrick', 0, side * 190, 24, 140, 30, 50, C.white, 0, see);
		p.shape('PB_DefaultMicroBrick', side * 157, 0, 168, 3, 160, 4, C.white, 0, glow);
		p.shape('PB_DefaultMicroBrick', 0, side * 157, 168, 154, 3, 4, C.white, 0, glow);
	}
});

// Wagons, and the crates they come in as loot.
for (const name of WAGONS) def(`wagon_${name}`, p => buildWagon(p, name));
for (const name of WAGONS.slice(1)) def(`crate_${name}`, p => buildCrate(p, name));

def('chest', p => {
	const use = interact();
	p.box(0, 0, 0, 25, 15, 10, C.wood, { components: use });
	p.box(0, 0, 20, 25, 15, 4, C.woodPale, { components: use });
	p.box(0, 18, 14, 5, 3, 5, C.brass, { material: 'BMC_Metallic', components: use });
});
// first aid and pipe bombs: the server puts the game's own model on this hidden brick, wide so it lands
// flat. Players only walk over these.
const model = p =>
	p.shape('PB_DefaultMicroBrick', 0, 0, 0, 13, 13, 4, C.white, 0, {
		collision: { ...LOOSE.collision, interaction: false },
		visibility: false,
		components: [
			{
				type: 'Component_Pickup_Item',
				data: {
					PickupOffsetDistance: 0,
					WeaponAmmoOverride: { bOverrideStartingAmmo: false, Resources: [] },
					bPickupAnimationEnabled: false,
					PickupRotation: { Pitch: 0, Yaw: 0, Roll: 0 },
				},
			},
		],
	});
def('health', model);
def('bomb', model);

// Mobs: a bot spawn brick holding the avatar, and with around(p) what stands around it. Sockets take the game's own cosmetic parts.
const bot = (name, parts, data, around) =>
	def(`mob_${name}`, p => {
		const Parts = Object.entries(parts).map(([socket, [part, colors, decal]]) => ({
			PartDescriptor: p.asset('BRPlayerPartDescriptor', part),
			DecalDescriptor: decal ? p.asset('BRPlayerDecalDescriptor', decal) : null,
			SocketName: `Part_${socket}`,
			Colors: Array.from({ length: 16 }, (_, i) => {
				const c = colors[i % colors.length];
				return { B: c[2], G: c[1], R: c[0], A: 255 };
			}),
			DescriptorVersion: 1,
		}));
		p.part('B_Bot_Spawn_Point', 0, 0, 0, 2, C.black, {
			radius: 20,
			visibility: false,
			components: [
				{
					type: 'Component_BotSpawn',
					data: {
						RespawnTime: 100000,
						CorpseTimeout: 2,
						Jumpyness: 0,
						AggroRange: 0,
						bCanTargetPlayers: false,
						bCanTargetBots: false,
						Skin: { Parts, ToolSkins: [], ToolColors: [] },
						...data,
					},
				},
			],
		});
		around?.(p);
	});
// Every slot of the arms and legs, because an empty one shows up white. Each is [part, colors].
const limbs = ({ arm, wrist, hand, leg, ankle, shoe }) =>
	Object.fromEntries(
		Object.entries({ Arm: arm, Wrist: wrist, Hand: hand, Leg: leg, Ankle: ankle, Shoe: shoe })
			.flatMap(([slot, part]) => [[`${slot}_L`, part], [`${slot}_R`, part]])
	);
const INK = [38, 38, 44];
bot(
	'thief',
	{
		Torso: ['PPD_Striped_Torso', [INK, C.white], 'PDD_Generic_Blank'],
		Head: ['PPD_Default_Head', [C.bone], 'PDD_Face_Neutral_Eyebrows'],
		Glasses: ['PPD_Domino_Mask', [INK]],
		Hat: ['PPD_Hat_Hooded_Cap', [INK]],
		...limbs({
			arm: ['PPD_Striped_Arm', [INK, C.white]],
			wrist: ['PPD_Striped_Wrist', [INK, C.white]],
			hand: ['PPD_Default_Hand', [C.bone]],
			leg: ['PPD_Default_Leg', [INK]],
			ankle: ['PPD_Default_Ankle', [INK]],
			shoe: ['PPD_Default_Shoe', [[90, 90, 98]]],
		}),
	},
	{ BotName: 'Thief', BotScale: 0.65 }
);
// office clothes, long worn out, and one hand down to the bone
const ROT = [122, 158, 92];
const RAGS = [74, 62, 54];
const zombie = (skin, shirt, tie) => ({
	Torso: ['PPD_Default_Torso', [shirt], 'PDD_Torso_DressShirt_Clean'],
	Torso_Accessory: ['PPD_Tie', [tie]],
	Head: ['PPD_Default_Head', [skin], 'PDD_Face_Neutral'],
	...limbs({
		arm: ['PPD_Sleeveless_Arm', [skin]],
		wrist: ['PPD_Default_Wrist', [skin]],
		hand: ['PPD_Default_Hand', [skin]],
		leg: ['PPD_Default_Leg', [RAGS]],
		ankle: ['PPD_Default_Ankle', [RAGS]],
		shoe: ['PPD_Default_Shoe', [INK]],
	}),
	Hand_R: ['PPD_Skeleton_Hand', [C.bone]],
	Ankle_L: ['PPD_Default_Ankle', [skin]],
});
[
	{ shirt: [150, 156, 150], tie: [122, 40, 36], more: { Hat: ['PPD_Hair_Quiff', [[70, 52, 38]]] } },
	{ shirt: [126, 140, 158], tie: [52, 60, 92], more: {} },
	{ shirt: [168, 158, 132], tie: [66, 84, 58], more: { Glasses: ['PPD_NerdGlasses', [INK]] } },
	{ shirt: [146, 118, 118], tie: [60, 46, 66], more: { Hat: ['PPD_Bob_Cut', [[128, 108, 82]]] } },
].forEach(({ shirt, tie, more }, i) => bot(`zombie_${i + 1}`, { ...zombie(ROT, shirt, tie), ...more }, { BotName: 'Zombie', BotScale: 1 }));
bot('frost', { ...zombie([132, 206, 246], [214, 238, 252], [40, 92, 190]), Hat: ['PPD_Hair_Quiff', [[240, 250, 255]]] }, { BotName: 'Frost Zombie', BotScale: 1.1 });
bot('fire', { ...zombie([226, 74, 22], [64, 26, 18], [255, 190, 30]), Hat: ['PPD_Hair_Quiff', [[255, 150, 20]]] }, { BotName: 'Fire Zombie', BotScale: 1 });
const OGRE = [86, 132, 78];
bot(
	'brute',
	{
		Torso: ['PPD_PlatedRobotTorso', [C.iron, C.brass, C.stoneDark], 'PDD_Generic_Blank'],
		Belt_Accessory: ['PPD_PrizefighterBelt', [C.brass, C.red]],
		Shoulder_Accessory_L: ['PPD_ShoulderGuard', [C.iron, C.brass]],
		Head: ['PPD_Head_Egg', [OGRE], 'PDD_Face_Neutral_Eyebrows'],
		...limbs({
			arm: ['PPD_Sleeveless_Arm', [OGRE]],
			wrist: ['PPD_Default_Wrist', [OGRE]],
			hand: ['PPD_Spiked_Glove', [C.black, C.iron]],
			leg: ['PPD_Default_Leg', [C.bark]],
			ankle: ['PPD_Default_Ankle', [C.bark]],
			shoe: ['PPD_Boot', [C.black]],
		}),
	},
	{ BotName: 'Brute', BotScale: 1.8 }
);
// a diver in a heavy suit, who comes down on people
bot(
	'stomper',
	{
		Torso: ['PPD_PlatedRobotTorso', [C.stoneDark, C.brass, C.iron], 'PDD_Generic_Blank'],
		Belt_Accessory: ['PPD_PrizefighterBelt', [C.brass, C.iron]],
		Head: ['PPD_DivingHelmet', [C.brass, C.iron, C.glass], 'PDD_Face_Neutral'],
		...limbs({
			arm: ['PPD_Default_Arm', [C.stoneDark]],
			wrist: ['PPD_PlatedRobotAnkle', [C.brass, C.iron, C.stoneDark]],
			hand: ['PPD_Default_Hand', [C.iron]],
			leg: ['PPD_Default_Leg', [C.stoneDark]],
			ankle: ['PPD_PlatedRobotAnkle', [C.brass, C.iron, C.stoneDark]],
			shoe: ['PPD_Boot', [C.brass]],
		}),
	},
	{ BotName: 'Stomper', BotScale: 2.1 }
);
// those who stay on the rim of the canyon
const perched = (coat, hat) => ({
	Torso: ['PPD_Default_Torso', [coat], 'PDD_Generic_Blank'],
	Torso_Accessory: ['PPD_ChestHarness', [INK, C.brass]],
	Head: ['PPD_Default_Head', [C.bone], 'PDD_Face_Neutral_Eyebrows'],
	Glasses: ['PPD_Domino_Mask', [INK]],
	Hat: hat,
	...limbs({
		arm: ['PPD_Default_Arm', [coat]],
		wrist: ['PPD_Default_Wrist', [coat]],
		hand: ['PPD_Default_Hand', [INK]],
		leg: ['PPD_Default_Leg', [INK]],
		ankle: ['PPD_Default_Ankle', [INK]],
		shoe: ['PPD_Boot', [INK]],
	}),
});
// on a hunting stand: four posts, a floor with a low wall around it, a roof, and a ladder
bot('sniper', perched([112, 104, 78], ['PPD_Hat_Hooded_Cap', [[112, 104, 78]]]), { BotName: 'Sniper', BotScale: 1.1 }, p => {
	const [dark, plank] = [[84, 64, 46], [122, 94, 66]];
	for (const x of [-45, 45]) for (const y of [-45, 45]) p.box(x, y, -200, 5, 5, 152, dark);
	p.box(0, 0, -8, 40, 40, 4, plank);
	for (const s of [-1, 1]) {
		p.box(0, 45 * s, -100, 40, 5, 4, dark).box(45 * s, 0, -100, 5, 40, 4, dark);
		p.box(0, 45 * s, -8, 40, 5, 16, plank);
	}
	p.box(45, 0, -8, 5, 40, 16, plank);
	p.box(0, 0, 104, 60, 60, 4, dark).box(0, 0, 112, 40, 40, 4, plank);
	for (const y of [-15, 15]) p.box(-55, y, -200, 5, 5, 106, [150, 122, 88]);
	for (let z = -180; z <= 0; z += 24) p.box(-55, 0, z, 5, 10, 4, [150, 122, 88]);
});
bot('rocketeer', perched(C.red, ['PPD_DivingHelmet', [C.red, C.iron, C.glass]]), { BotName: 'Rocketeer', BotScale: 1.3 });
const DENIM = [62, 70, 98];
bot(
	'bandit',
	{
		Hat: ['PPD_Hair_Ducktail', [[58, 42, 32]]],
		Torso: ['PPD_Default_Torso', [[196, 178, 140]], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_Jacket', [C.bark, C.woodPale]],
		Head: ['PPD_Default_Head', [C.bone], 'PDD_Face_Neutral_Eyebrows'],
		Glasses: ['PPD_Domino_Mask', [C.red]],
		...limbs({
			arm: ['PPD_Default_Arm', [C.bark]],
			wrist: ['PPD_Default_Wrist', [C.bark]],
			hand: ['PPD_Default_Hand', [INK]],
			leg: ['PPD_Default_Leg', [DENIM]],
			ankle: ['PPD_Default_Ankle', [DENIM]],
			shoe: ['PPD_Boot', [INK]],
		}),
	},
	{ BotName: 'Bandit', BotScale: 1, RunSpeed: 0.8, Jumpyness: 0.4 }
);
// in white from head to toe, so that players find it behind the others
const COAT = [240, 240, 236];
bot(
	'healer',
	{
		Torso: ['PPD_Default_Torso', [COAT], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_ChestHarness', [C.red, C.white]],
		Pack_Accessory: ['PPD_OldRadio', [COAT, C.red, C.red, C.iron]],
		Head: ['PPD_Default_Head', [C.bone], 'PDD_Face_Neutral_Eyebrows'],
		Glasses: ['PPD_Domino_Mask', [C.red]],
		Hat: ['PPD_Hat_Hooded_Cap', [COAT]],
		...limbs({
			arm: ['PPD_Default_Arm', [COAT]],
			wrist: ['PPD_Default_Wrist', [C.red]],
			hand: ['PPD_Default_Hand', [COAT]],
			leg: ['PPD_Default_Leg', [COAT]],
			ankle: ['PPD_Default_Ankle', [COAT]],
			shoe: ['PPD_Boot', [C.red]],
		}),
	},
	{ BotName: 'Healer', BotScale: 1 }
);
// a soldier behind sandbags, which go down into uneven ground
const OLIVE = [92, 98, 62];
const SAND = [[186, 164, 120], [172, 150, 108], [198, 176, 134]];
bot(
	'gunner',
	{
		Hat: ['PPD_DivingHelmet', [OLIVE, C.iron, INK, C.yellow]],
		Torso: ['PPD_Default_Torso', [OLIVE], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_ChestHarness', [INK, C.brass]],
		Head: ['PPD_Default_Head', [C.bone], 'PDD_Face_Neutral_Eyebrows'],
		Glasses: ['PPD_Domino_Mask', [INK]],
		...limbs({
			arm: ['PPD_Default_Arm', [OLIVE]],
			wrist: ['PPD_Default_Wrist', [OLIVE]],
			hand: ['PPD_Default_Hand', [INK]],
			leg: ['PPD_Default_Leg', [[72, 76, 50]]],
			ankle: ['PPD_Default_Ankle', [[72, 76, 50]]],
			shoe: ['PPD_Boot', [INK]],
		}),
	},
	{ BotName: 'Gunner', BotScale: 1.1 },
	p => {
		[-28, -14, 0, 14].forEach((z, row) => {
			for (const s of [-1, 1]) {
				const shift = row % 2 ? 8 : -8;
				[-36 + shift, shift, 36 + shift].forEach((at, i) => {
					p.box(Math.max(-40, Math.min(40, at)), 52 * s, z, i === 1 ? 17 : 16 - Math.abs(shift) / 2, 8, 7, SAND[(i + row) % 3]);
				});
				[-22, 22].forEach((at, i) => p.box(52 * s, at, z, 8, 21, 7, SAND[(i + row + 1) % 3]));
			}
		});
	}
);
bot(
	'bomber',
	{
		Torso: ['PPD_Default_Torso', [C.red], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_ChestHarness', [INK, C.yellow]],
		Pack_Accessory: ['PPD_OldRadio', [INK, C.red, C.yellow, C.iron]],
		Head: ['PPD_Default_Head', [INK], 'PDD_Generic_Blank'],
		Hat: ['PPD_DivingHelmet', [C.brass, C.iron, INK, C.yellow]],
		...limbs({
			arm: ['PPD_Default_Arm', [C.red]],
			wrist: ['PPD_Default_Wrist', [INK]],
			hand: ['PPD_Default_Hand', [INK]],
			leg: ['PPD_Default_Leg', [INK]],
			ankle: ['PPD_Default_Ankle', [INK]],
			shoe: ['PPD_Boot', [C.red]],
		}),
	},
	{ BotName: 'Bomber', BotScale: 0.9 }
);
bot(
	'boss',
	{
		Torso: ['PPD_Mecha_Torso', [C.red, C.black, C.iron], null],
		Head: ['PPD_MonoEye', [C.black, C.red], null],
		Shoulder_Accessory_R: ['PPD_Cyborg_Shoulder', [C.iron, C.red, C.black]],
		...limbs({
			arm: ['PPD_Cyborg_Arm', [C.red, C.black]],
			wrist: ['PPD_Cyborg_Wrist', [C.black, C.red, C.iron]],
			hand: ['PPD_Robot_Claw', [C.iron, C.black]],
			leg: ['PPD_AndroidLeg', [C.black, C.red, C.iron]],
			ankle: ['PPD_PlatedRobotAnkle', [C.red, C.black, C.iron]],
			shoe: ['PPD_Cyborg_Shoe', [C.black, C.red]],
		}),
	},
	{ BotName: 'Railbreaker', BotScale: 3 }
);

// Those that live in only one of the lands. A toad of a man from the swamp, in waders:
const TOAD = [[104, 128, 66], [178, 176, 112]];
bot(
	'spitter',
	{
		Torso: ['PPD_Default_Torso', [TOAD[0]], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_Waders', [[84, 72, 48], [84, 72, 48], C.bark]],
		Head: ['PPD_Head_Egg', [TOAD[0]], 'PDD_Face_Neutral'],
		...limbs({
			arm: ['PPD_Sleeveless_Arm', [TOAD[0]]],
			wrist: ['PPD_Default_Wrist', [TOAD[0]]],
			hand: ['PPD_Default_Hand', [TOAD[1]]],
			leg: ['PPD_Default_Leg', [[84, 72, 48]]],
			ankle: ['PPD_BaggyAnkle', [[84, 72, 48], C.bark]],
			shoe: ['PPD_Paw', [TOAD[0], TOAD[1]]],
		}),
	},
	{ BotName: 'Spitter', BotScale: 1.25 }
);
// a swordsman in a long coat:
const PLUM = [104, 44, 74];
bot(
	'duelist',
	{
		Torso: ['PPD_Default_Torso', [C.white], 'PDD_Torso_Peacoat'],
		Torso_Accessory: ['PPD_Jacket', [PLUM, INK]],
		Belt_Accessory: ['PPD_PrizefighterBelt', [INK, C.brass]],
		Head: ['PPD_Default_Head', [C.bone], 'PDD_Face_Neutral_Eyebrows'],
		Hat: ['PPD_Hair_Ducktail', [INK]],
		...limbs({
			arm: ['PPD_Default_Arm', [PLUM]],
			wrist: ['PPD_Default_Wrist', [PLUM]],
			hand: ['PPD_Default_Hand', [C.bone]],
			leg: ['PPD_Default_Leg', [INK]],
			ankle: ['PPD_Default_Ankle', [INK]],
			shoe: ['PPD_Boot', [PLUM]],
		}),
	},
	{ BotName: 'Duelist', BotScale: 1.1 }
);
// a fisher with an angler's hat and one wooden leg:
const SEA = [52, 96, 110];
bot(
	'harpooner',
	{
		Torso: ['PPD_Striped_Torso', [C.white, SEA], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_ChestHarness', [C.bark, C.brass]],
		Head: ['PPD_Default_Head', [[176, 124, 86]], 'PDD_Face_Neutral_Eyebrows'],
		Hat: ['PPD_Hat_Angler', [[186, 166, 118], SEA]],
		...limbs({
			arm: ['PPD_Striped_Sleeveless_Arm', [C.white, SEA]],
			wrist: ['PPD_Default_Wrist', [[176, 124, 86]]],
			hand: ['PPD_Default_Hand', [[176, 124, 86]]],
			leg: ['PPD_Default_Leg', [SEA]],
			ankle: ['PPD_Default_Ankle', [SEA]],
			shoe: ['PPD_Boot', [C.bark]],
		}),
		Leg_L: ['PPD_Peg_Leg', [C.wood, C.bark]],
	},
	{ BotName: 'Harpooner', BotScale: 1.15 }
);
// Those that come with the zombies. A runner in shorts and a headband:
const SKIN = [112, 148, 96];
bot(
	'runner',
	{
		Torso: ['PPD_Thin_Striped_Torso', [[232, 126, 36], C.white], 'PDD_Generic_Blank'],
		Head: ['PPD_Default_Head', [SKIN], 'PDD_Face_Neutral'],
		Hat: ['PPD_Hair_Ducktail', [[64, 48, 36]]],
		...limbs({
			arm: ['PPD_Sleeveless_Arm', [SKIN]],
			wrist: ['PPD_Default_Wrist', [C.white]],
			hand: ['PPD_Default_Hand', [SKIN]],
			leg: ['PPD_Default_Leg', [INK]],
			ankle: ['PPD_Default_Ankle', [SKIN]],
			shoe: ['PPD_Default_Shoe', [[232, 126, 36]]],
		}),
	},
	{ BotName: 'Runner', BotScale: 0.9 }
);
// a small one with ears and the legs of a hare:
const FUR = [128, 130, 134];
bot(
	'hopper',
	{
		Torso: ['PPD_Default_Torso', [FUR], 'PDD_Generic_Blank'],
		Head: ['PPD_Head_Egg', [FUR], 'PDD_Face_Neutral_Eyebrows'],
		Hat: ['PPD_MouseEars', [FUR, [92, 94, 98]]],
		...limbs({
			arm: ['PPD_Sleeveless_Arm', [FUR]],
			wrist: ['PPD_Default_Wrist', [FUR]],
			hand: ['PPD_Paw', [[186, 188, 192], FUR]],
			leg: ['PPD_DigitigradeLeg', [FUR]],
			ankle: ['PPD_DigitigradeAnkle', [FUR]],
			shoe: ['PPD_Paw', [[186, 188, 192], FUR]],
		}),
	},
	{ BotName: 'Hopper', BotScale: 0.75 }
);
// a baseball player:
const TEAM = [40, 72, 148];
bot(
	'pitcher',
	{
		Torso: ['PPD_Thin_Striped_Torso', [C.white, TEAM], 'PDD_Generic_Blank'],
		Belt_Accessory: ['PPD_PrizefighterBelt', [INK, C.brass]],
		Head: ['PPD_Default_Head', [SKIN], 'PDD_Face_Neutral_Eyebrows'],
		Hat: ['PPD_Hat_Hooded_Cap', [TEAM]],
		...limbs({
			arm: ['PPD_Default_Arm', [C.white]],
			wrist: ['PPD_Default_Wrist', [SKIN]],
			hand: ['PPD_Default_Hand', [SKIN]],
			leg: ['PPD_Default_Leg', [C.white]],
			ankle: ['PPD_Default_Ankle', [TEAM]],
			shoe: ['PPD_Default_Shoe', [INK]],
		}),
		Hand_L: ['PPD_RiotGauntlet', [C.bark, C.bark, C.bark]],
	},
	{ BotName: 'Pitcher', BotScale: 0.95 }
);
// a miner who has been below for too long:
bot(
	'digger',
	{
		Torso: ['PPD_Checkered_Torso', [[132, 52, 40], [84, 34, 28]], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_Waders', [[66, 74, 96], [66, 74, 96], INK]],
		Head: ['PPD_Default_Head', [[150, 140, 126]], 'PDD_Face_Neutral'],
		Hat: ['PPD_DivingHelmet', [C.yellow, C.iron, C.glass, C.yellow]],
		...limbs({
			arm: ['PPD_Default_Arm', [[132, 52, 40]]],
			wrist: ['PPD_Default_Wrist', [[132, 52, 40]]],
			hand: ['PPD_Default_Hand', [C.bark]],
			leg: ['PPD_Default_Leg', [[66, 74, 96]]],
			ankle: ['PPD_BaggyAnkle', [[66, 74, 96], C.bark]],
			shoe: ['PPD_Boot', [C.bark]],
		}),
	},
	{ BotName: 'Digger', BotScale: 0.95 }
);
// one in the red coat of a marching band:
bot(
	'drummer',
	{
		Torso: ['PPD_Default_Torso', [[172, 32, 36]], 'PDD_Generic_Blank'],
		Torso_Accessory: ['PPD_ChestHarness', [C.white, C.brass]],
		Pack_Accessory: ['PPD_OldRadio', [C.white, [172, 32, 36], C.brass, C.brass]],
		Shoulder_Accessory_L: ['PPD_ShoulderGuard', [C.brass, C.brass]],
		Shoulder_Accessory_R: ['PPD_ShoulderGuard', [C.brass, C.brass]],
		Head: ['PPD_Default_Head', [SKIN], 'PDD_Face_Neutral_Eyebrows'],
		Hat: ['PPD_Hat_Hooded_Cap', [[172, 32, 36]]],
		...limbs({
			arm: ['PPD_Default_Arm', [[172, 32, 36]]],
			wrist: ['PPD_Default_Wrist', [C.white]],
			hand: ['PPD_Default_Hand', [C.white]],
			leg: ['PPD_Default_Leg', [C.white]],
			ankle: ['PPD_Default_Ankle', [INK]],
			shoe: ['PPD_Boot', [INK]],
		}),
	},
	{ BotName: 'Drummer', BotScale: 1.1 }
);
// where they strike. One brick that goes deep, so that rough ground doesn't hide it
const zone = (name, shape, hx, hy) =>
	def(`zone_${name}`, p => p.shape(shape, 0, 0, -60, hx, hy, 42, [255, 0, 0], 0, { material: 'BMC_Hologram', collision: false }));
zone('spit', 'PB_DefaultPole', 130, 130);
zone('stone', 'PB_DefaultPole', 80, 80);
zone('hop', 'PB_DefaultPole', 85, 85);
zone('dig', 'PB_DefaultPole', 85, 85);
zone('dash', 'PB_DefaultMicroBrick', 320, 60);
zone('harpoon', 'PB_DefaultMicroBrick', 380, 26);
def('stone', p => p.shape('PB_DefaultOcto', 0, 0, 0, 10, 10, 8, C.stoneDark, 0, { collision: false }));
def('mud', p =>
	p
		.shape('PB_DefaultOcto', 0, 0, 0, 15, 15, 10, C.bark, 0, { collision: false })
		.shape('PB_DefaultMicroBrick', 0, 0, 20, 8, 8, 4, [116, 96, 58], 0, { collision: false })
);

// Drones: a body with an eye on each side, four rotors on arms, and a gun or a bomb below. Only shots hit
// them, so that they never get stuck.
const drone = (name, eye, below) =>
	def(`drone_${name}`, p => {
		const o = { collision: { player: false, weapon: true, interaction: false, physics: false } };
		const glow = { ...o, material: 'BMC_Glow' };
		p.box(0, 0, 0, 14, 14, 6, C.black, o).box(0, 0, 12, 9, 9, 2, C.iron, { ...o, material: 'BMC_Metallic' });
		for (const s of [-1, 1]) {
			p.box(15 * s, 0, 4, 1, 6, 2, eye, glow).box(0, 15 * s, 4, 6, 1, 2, eye, glow);
			for (const t of [-1, 1]) {
				p.box(18 * s, 13 * t, 8, 4, 1, 1, C.iron, o).box(23 * s, 12 * t, 8, 1, 9, 1, C.iron, o);
				p.box(23 * s, 24 * t, 6, 3, 3, 4, C.black, o);
				p.shape('PB_DefaultPole', 23 * s, 24 * t, 14, 12, 12, 1, C.glass, 0, { ...o, material: 'BMC_Glass' });
				p.box(23 * s, 24 * t, 16, 2, 2, 1, eye, glow);
			}
		}
		below(p, o);
		// its rotors and its motor, in this order: the server sets how fast they sound
		for (const [i, sound] of ['BA_Fans_Air_Purifier_Fan_1', 'BA_Electric_Motor_1'].entries())
			p.shape('PB_DefaultMicroBrick', 0, 0, 17 + i * 3, 1, 1, 1, C.black, 0, {
				visibility: false,
				collision: false,
				components: [
					{
						type: 'Component_AudioEmitter',
						data: {
							AudioDescriptor: p.asset('BrickAudioDescriptor', sound),
							bEnabled: true,
							VolumeMultiplier: 0.4,
							PitchMultiplier: 1.4,
							FadeInTime: 0.4,
							FadeOutTime: 0.3,
							InnerRadius: 150,
							MaxDistance: 2000,
						},
					},
				],
			});
		// the gate that sets it spinning when it falls
		p.part('B_1x1_Gate_Exec_Entity_SetAngularVelocity', 0, 0, 24, 2, C.black, {
			visibility: false,
			collision: false,
			components: [{ type: 'BrickComponentType_Exec_Entity_SetAngularVelocity', data: {} }],
		});
	});
drone('gun', [255, 48, 40], (p, o) => {
	p.box(0, 0, -6, 5, 5, 3, C.iron, { ...o, material: 'BMC_Metallic' }).box(0, 0, -18, 2, 2, 6, C.black, o);
});
drone('bomb', [255, 150, 30], (p, o) => {
	p.box(0, 0, -4, 7, 7, 2, C.iron, o).box(0, 0, -20, 6, 6, 8, C.red, o).box(0, 0, -23, 4, 4, 1, C.black, o);
});

// what hops off somebody who is healed: the server writes the plus on it
def('mark', p => p.shape('PB_DefaultMicroBrick', 0, 0, 0, 1, 1, 1, C.black, 0, { visibility: false, collision: false }));

// the speakers of a Railbreaker: the server gives each one its note
def('voices', p => {
	for (let i = 0; i < 5; i++)
		p.shape('PB_DefaultMicroBrick', 0, 0, i * 2, 1, 1, 1, C.black, 0, {
			visibility: false,
			collision: false,
			components: [
				{
					type: 'Component_AudioEmitter',
					data: {
						AudioDescriptor: p.asset('BrickAudioDescriptor', 'BA_Synth_Basic_Sawtooth'),
						bEnabled: false,
						VolumeMultiplier: 0.1,
						PitchMultiplier: 0.3,
						FadeInTime: 0.05,
						FadeOutTime: 0.3,
						InnerRadius: 1000,
						MaxDistance: 4500,
					},
				},
			],
		});
});

console.log(`${Object.keys(out).length} prefabs written`);
