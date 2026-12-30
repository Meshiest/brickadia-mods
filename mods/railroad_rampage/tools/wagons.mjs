// The wagons, after real ones: a small tank engine, a plank wagon, a workshop boxcar, an armored gun
// wagon, a powder wagon, a scrapyard crane, a
// hospital car, and an open gun tub. Sizes are half sizes in grid units. x runs along the train with the front at
// +100, and z is from the ground. About 30 units are a meter.
import { C, decal, interact, marker, nameTag, top } from './prefab.mjs';

const METAL = { material: 'BMC_Metallic' };
const GLOW = { material: 'BMC_Glow' };
const GLASS = { material: 'BMC_Glass' };
const T = {
	black: [24, 25, 27],
	iron: [42, 44, 47],
	gun: [62, 65, 69],
	steel: [118, 121, 124],
	green: [38, 52, 45],
	oxide: [104, 38, 30],
	boxcar: [92, 50, 39],
	boxcarDark: [78, 42, 33],
	armor: [82, 86, 74],
	armorDark: [66, 70, 60],
	brass: [160, 126, 62],
	wood: [88, 68, 50],
	woodDark: [72, 56, 42],
	woodPale: [128, 102, 74],
	lamp: [255, 226, 170],
	fire: [255, 122, 34],
	gold: [214, 160, 44],
	hazard: [206, 164, 40],
	copper: [150, 84, 48],
	cream: [214, 206, 186],
	creamDark: [192, 184, 164],
	cross: [168, 30, 34],
	goldPale: [244, 200, 96],
	goldDark: [168, 118, 32],
	rose: [196, 62, 122],
	cherry: [112, 34, 26],
	cherryDark: [78, 24, 20],
	neon: [[255, 196, 40], [255, 132, 28], [255, 62, 44], [236, 48, 140], [150, 70, 240], [50, 150, 255]],
};
const SIDES = [-1, 1];

class Kit {
	constructor(p, use) {
		this.p = p;
		this.use = { components: use };
	}
	// a studded brick where the size allows it, with its bottom at z
	brick(x, y, z, hx, hy, hz, color, o = {}) {
		const studs = hx % 5 === 0 && hy % 5 === 0 && hz % 2 === 0;
		this.p.box(x, y, z, hx, hy, hz, color, {
			asset: studs ? 'PB_DefaultBrick' : 'PB_DefaultMicroBrick',
			...this.use,
			...o,
		});
		return this;
	}
	// A plate on its side, so its studs look like rivets. toward is the way they face: '+x', '-x',
	// '+y', or '-y'. half is half its length across, and both it and hz are fives.
	plate(toward, x, y, z, half, hz, color, o = {}) {
		this.p.sideways(toward, x, y, z, half, hz, 2, color, { ...this.use, ...o });
		return this;
	}
	slope(x, y, z, hx, hy, hz, color, turn, o = {}) {
		this.p.shape('PB_DefaultMicroRamp', x, y, z, hx, hy, hz, color, turn, { ...this.use, ...o });
		return this;
	}
	// a round pipe, tank, or wheel on its side, centered on (x, y, z)
	roll(axis, x, y, z, r, half, color, o = {}) {
		this.p.roll(axis, x, y, z, r, half, color, { ...this.use, ...o });
		return this;
	}
	// an upright round piece from z up to top
	post(x, y, z, top, r, color, o = {}) {
		this.p.shape('PB_DefaultPole', x, y, z, r, r, (top - z) / 2, color, 0, { ...this.use, ...o });
		return this;
	}
	// A wheel on each side, r in radius, standing on the rails.
	wheels(x, r) {
		for (const s of SIDES) this.p.wheel(x, 34 * s, 6 + r, r, s);
		return this;
	}
	// the horn: one hidden speaker for each note, a waveform with its frequency and volume
	horn(x, y, z) {
		// a chord of five, an octave below that of a big diesel. The waveforms play 440 Hz
		const notes = [
			['Sawtooth', 311, 0.16],
			['Square', 370, 0.09],
			['Sawtooth', 415, 0.14],
			['Square', 494, 0.08],
			['Sawtooth', 622, 0.1],
		];
		notes.forEach(([wave, hz, volume], i) =>
			this.p.shape('PB_DefaultMicroBrick', x, y, z + i * 2, 1, 1, 1, T.black, 0, {
				visibility: false,
				collision: false,
				components: [
					{
						type: 'Component_AudioEmitter',
						data: {
							AudioDescriptor: this.p.asset('BrickAudioDescriptor', `BA_Synth_Basic_${wave}`),
							bEnabled: false,
							VolumeMultiplier: volume,
							PitchMultiplier: hz / 2 / 440,
							FadeInTime: 0.03,
							FadeOutTime: 0.18,
							InnerRadius: 1500,
							MaxDistance: 9000,
						},
					},
				],
			})
		);
		return this;
	}
	// what rides the line: hidden, and nothing bumps into it
	follower() {
		this.p.part('B_Joint_RailFollower_Rigid', 0, 0, 0, 12, T.black, {
			visibility: false,
			collision: false,
			components: [
				{ type: 'BrickComponentType_Internal_RailFollower_Rigid', data: { bEnabled: true, Speed: 0 } },
				{
					// the rumble of the wheels, which the server turns on while the train moves
					type: 'Component_AudioEmitter',
					data: {
						AudioDescriptor: this.p.asset('BrickAudioDescriptor', 'BA_Machines_Metal_Mechanical_Rail_1'),
						bEnabled: false,
						VolumeMultiplier: 0.14,
						FadeInTime: 0.5,
						FadeOutTime: 0.5,
						InnerRadius: 40,
						MaxDistance: 900,
					},
				},
			],
		});
		return this;
	}
	// a step that hangs from the edge of the deck at z
	step(x, z) {
		for (const s of SIDES) this.brick(x, 38 * s, 14, 4, 1, (z - 14) / 2, T.iron).brick(x, 35 * s, 12, 4, 4, 1, T.gun);
		return this;
	}
	// A running board along each side, low enough to step on, where players ride and reach the hatches. It
	// ends just before the one of the next wagon.
	boards() {
		for (const s of SIDES) {
			[-75, -25, 25, 75].forEach((x, i) => this.brick(x, 59 * s, 10, 25, 15, 2, i % 2 ? T.wood : T.woodDark));
			this.brick(0, 75 * s, 10, 100, 1, 2, T.iron);
			for (const x of [-80, -28, 28, 80]) this.brick(x, 54 * s, 7, 3, 14, 1, T.gun);
		}
		return this;
	}
	// A gold hatch on each side that sells an upgrade: the one of this wagon, unless another is named. y
	// is where its side ends, and z its bottom.
	hatch(x, y, z, name = 'Upgrade', icon = 'circle-up', word = 'UPGRADE', color = T.iron) {
		for (const s of SIDES) {
			const o = { components: interact(name) };
			const sign = (label, size) => ({ components: [...interact(name), ...decal(label, size, s)] });
			this.brick(x, (y + 1) * s, z, 8, 1, 12, T.gold, { ...METAL, ...o });
			this.brick(x, (y + 3) * s, z + 9, 6, 1, 7, color, sign(`<icon>${icon}</>`, 7));
			this.brick(x, (y + 3) * s, z + 2, 7, 1, 3, T.black, sign(word, 2));
		}
		return this;
	}
	// A hidden brick that holds a model, which the server picks by this name.
	model(name, x, y, z, yaw = 0) {
		this.p.shape('PB_DefaultMicroBrick', x, y, z, 1, 1, 1, T.black, 0, {
			visibility: false,
			collision: false,
			components: [
				{
					type: 'Component_Pickup_Item',
					data: {
						ItemNameOverride: name,
						PickupOffsetDistance: 0,
						WeaponAmmoOverride: { bOverrideStartingAmmo: false, Resources: [] },
						bPickupAnimationEnabled: false,
						PickupRotation: { Pitch: 0, Yaw: yaw, Roll: 0 },
					},
				},
			],
		});
		return this;
	}
	// a low curved roof from z up, 12 tall at its ridge
	roof(x, z, hx, color, o = {}) {
		this.brick(x, 0, z, hx, 40, 1, color, o);
		for (const s of SIDES) {
			const turn = s > 0 ? 1 : 3;
			this.slope(x, 30 * s, z + 2, hx, 10, 2, color, turn, o).slope(x, 14 * s, z + 6, hx, 6, 1, color, turn, o);
		}
		return this.brick(x, 0, z + 2, hx, 20, 2, color, { asset: 'PB_DefaultTile', ...o }).brick(x, 0, z + 6, hx, 8, 1, color, o);
	}
	// The frame of a four-wheel wagon with leaf springs, and its plank deck, which ends at 46.
	flatbed() {
		this.follower().brick(0, 0, 24, 95, 26, 9, T.black);
		[[-75, 20], [-35, 20], [0, 15], [35, 20], [75, 20]].forEach(([x, hx], i) =>
			this.brick(x, 0, 42, hx, 40, 2, i % 2 ? T.wood : T.woodDark)
		);
		for (const x of [-56, 56]) this.wheels(x, 13);
		for (const s of SIDES) {
			this.brick(0, 38 * s, 34, 95, 2, 4, T.iron).brick(0, 39 * s, 19, 30, 1, 1, T.gun);
			this.brick(97 * s, 0, 28, 2, 40, 7, T.black).brick(102 * s, 0, 30, 3, 4, 4, T.gun, METAL);
			for (const x of [-56, 56]) {
				this.brick(x, 39 * s, 15, 5, 2, 4, T.gun);
				for (const side of SIDES) this.brick(x + 7 * side, 38 * s, 13, 1, 1, 7, T.iron);
				this.brick(x, 39 * s, 27, 8, 1, 1, T.steel).brick(x, 39 * s, 29, 14, 1, 1, T.gun).brick(x, 39 * s, 31, 18, 1, 1, T.steel);
			}
		}
		return this;
	}
}

function engine(k) {
	// frame, wheels, and rods
	k.follower().brick(0, 0, 24, 95, 26, 8, T.black);
	for (const x of [-44, 0, 44]) k.wheels(x, 16);
	k.brick(0, 0, 40, 95, 40, 2, T.iron);
	k.brick(97, 0, 26, 2, 40, 8, T.oxide).brick(-97, 0, 26, 2, 40, 8, T.oxide).step(90, 40).step(-70, 40);
	for (const s of SIDES) {
		k.brick(102 * s, 0, 28, 3, 4, 4, T.gun, METAL);
		for (const x of [-44, 0, 44]) k.roll('y', x, 38 * s, 22, 4, 1, T.steel, METAL).roll('y', x, 38 * s, 14, 3, 1, T.steel, METAL);
		k.brick(0, 40 * s, 12, 48, 1, 2, T.steel, METAL).brick(30, 42 * s, 12, 30, 1, 2, T.steel, METAL);
		k.roll('x', 72, 35 * s, 20, 9, 12, T.black).brick(72, 36 * s, 30, 12, 8, 5, T.iron);
	}
	// boiler and smokebox
	k.brick(11, 0, 44, 44, 14, 5, T.black).brick(73, 0, 44, 14, 16, 4, T.black);
	for (const [x, half] of [[-22, 13], [6, 13], [34, 13], [53, 4]]) k.roll('x', x, 0, 72, 17, half, T.gun);
	for (const x of [-8, 20, 48]) k.roll('x', x, 0, 72, 18, 1, T.iron);
	k.roll('x', 73, 0, 72, 19, 16, T.black)
		.roll('x', 90, 0, 72, 17, 1, T.iron)
		.roll('x', 92, 0, 72, 13, 1, T.black)
		.roll('x', 94, 0, 72, 3, 1, T.steel, METAL);
	k.horn(76, 0, 120);
	k.post(76, 0, 91, 95, 10, T.black).post(76, 0, 95, 113, 7, T.black).post(76, 0, 113, 117, 9, T.iron);
	k.roll('x', 90, 0, 96, 5, 3, T.black).roll('x', 94, 0, 96, 4, 1, T.lamp, GLOW);
	// the headlight shines along the track
	k.p.shape('PB_DefaultMicroBrick', 98, 0, 95, 1, 1, 1, T.black, 0, {
		visibility: false,
		collision: false,
		components: [
			{
				type: 'Component_SpotLight',
				data: {
					bEnabled: true,
					Brightness: 150,
					Radius: 2000,
					InnerConeAngle: 14,
					OuterConeAngle: 30,
					Rotation: { Pitch: 354, Yaw: 0, Roll: 0 },
					bUseBrickColor: false,
					Color: { R: 255, G: 226, B: 170, A: 255 },
				},
			},
		],
	});
	k.post(34, 0, 89, 97, 10, T.green).post(34, 0, 97, 101, 8, T.green).post(34, 0, 101, 103, 5, T.green);
	k.post(6, 0, 89, 95, 8, T.gun).post(6, 0, 95, 97, 6, T.gun);
	for (const y of [-4, 4]) k.post(-20, y, 89, 97, 2, T.brass, METAL);
	k.post(56, 30, 44, 62, 5, T.gun).post(56, 30, 62, 66, 3, T.iron).brick(56, -30, 44, 6, 5, 4, T.woodDark);
	// water tanks, with a labeled hatch for each upgrade on both sides
	const hatches = [
		['Pack', 'bag-shopping', 'PACK', [64, 122, 70]],
		['Boots', 'person-running', 'BOOTS', [150, 146, 136]],
		['Arm', 'hand-fist', 'THROW', [158, 62, 56]],
		['Health', 'heart', 'HEALTH', [176, 44, 78]],
		['Gun', 'gun', 'GUN', [196, 156, 44]],
		['Tools', 'hammer', 'TOOLS', [184, 98, 46]],
	];
	for (const s of SIDES) {
		for (const [x, hx] of [[-25, 10], [5, 20], [35, 10]]) k.brick(x, 28 * s, 44, hx, 10, 6, T.green);
		for (const x of [-15, 25]) k.brick(x, 28 * s, 56, 20, 10, 6, T.green).brick(x, 28 * s, 68, 20, 10, 2, T.green);
		k.post(5, 28 * s, 72, 76, 6, T.iron).roll('x', 26, 20 * s, 84, 1, 60, T.steel, METAL).post(73, 24 * s, 44, 64, 3, T.black);
		hatches.forEach(([name, icon, word, color], i) => {
			// an icon, and a word under it
			const x = -23 + 11 * i;
			const o = { components: interact(name) };
			const sign = (label, size) => ({ components: [...interact(name), ...decal(label, size, s)] });
			k.brick(x, 39 * s, 47, 5, 1, 11, T.iron, o);
			k.brick(x, 41 * s, 55, 5, 1, 6, color, sign(`<icon>${icon}</>`, 5)).brick(x, 41 * s, 48, 5, 1, 3, T.black, sign(word, 2));
		});
		// cab sides
		for (const z of [44, 56]) k.brick(-55, 35 * s, z, 20, 5, 6, T.green);
		k.brick(-55, 35 * s, 68, 20, 5, 2, T.iron).brick(-55, 35 * s, 96, 20, 5, 1, T.green);
		for (const x of [-70, -40]) k.brick(x, 35 * s, 72, 5, 5, 12, T.green);
		k.brick(-55, 41 * s, 53, 9, 1, 4, T.brass, METAL);
		k.brick(-37, 16 * s, 84, 1, 12, 6, [170, 190, 196], GLASS);
	}
	k.brick(-37, 0, 44, 2, 30, 20, T.green).brick(-37, 0, 84, 2, 4, 6, T.green);
	k.roll('x', -40, 0, 66, 14, 1, T.black).roll('x', -42, 0, 58, 5, 1, T.fire, GLOW);
	for (const y of [-6, 6]) k.roll('x', -42, y, 74, 3, 1, T.brass, METAL);
	marker(k.p, 0, 0, 360, 'train', 255, 238, 88);
	k.roof(-55, 98, 25, T.black).brick(-55, 0, 106, 8, 5, 2, T.iron);
	// coal bunker
	for (const z of [44, 56]) k.brick(-85, 0, z, 10, 40, 6, T.green);
	for (const s of SIDES) k.brick(-85, 35 * s, 68, 10, 5, 4, T.green);
	k.brick(-93, 0, 68, 2, 30, 4, T.green).brick(-83, 0, 68, 8, 30, 2, T.black).roll('x', -96, 25, 60, 3, 1, [190, 30, 24], GLOW);
	[[-22, 8, 10], [-6, 8, 14], [10, 8, 12], [24, 6, 8]].forEach(([y, reach, h]) => k.p.dome(-83, y, 72, reach, h, T.black));
}

function storage(k) {
	k.flatbed();
	for (const s of SIDES) {
		[46, 56, 66, 76].forEach((z, i) => {
			const split = i % 2 ? -31 : 25;
			const [a, b] = [(split - 95) / 2, (split + 95) / 2];
			k.brick(a, 38 * s, z, a + 95, 2, 5, i % 2 ? T.wood : T.woodDark).brick(b, 38 * s, z, 95 - b, 2, 5, i % 2 ? T.woodDark : T.wood);
			k.brick(93 * s, 0, z, 2, 36, 5, i % 2 ? T.woodDark : T.wood);
		});
		k.brick(0, 38 * s, 86, 95, 2, 1, T.iron).brick(93 * s, 0, 86, 2, 36, 1, T.iron);
		// riveted corners, posts, and the drop door
		for (const x of [-90, 90]) k.plate(s > 0 ? '+y' : '-y', x, 42 * s, 46, 5, 20, T.iron);
		for (const x of [-64, -38, 38, 64]) k.brick(x, 41 * s, 34, 2, 1, 26, T.iron);
		for (const x of [-15, 15]) k.brick(x, 41 * s, 40, 2, 1, 23, T.gun);
		k.brick(0, 41 * s, 71, 12, 1, 1, T.gun);
		// the ammo box
		const ammo = { components: interact('Ammo') };
		const sign = (label, size) => ({ components: [...interact('Ammo'), ...decal(label, size, s)] });
		k.brick(27, 42 * s, 44, 9, 2, 9, T.armorDark, ammo).brick(27, 42 * s, 62, 9, 2, 1, T.iron, ammo);
		k.brick(27, 45 * s, 51, 8, 1, 5, T.armor, sign('<icon>crosshairs</>', 6)).brick(27, 45 * s, 46, 8, 1, 2, T.black, sign('AMMO', 2.6));
		// the meds box
		const meds = { components: interact('Meds') };
		const label = (text, size) => ({ components: [...interact('Meds'), ...decal(text, size, s)] });
		k.brick(-51, 42 * s, 44, 9, 2, 9, T.armorDark, meds).brick(-51, 42 * s, 62, 9, 2, 1, T.iron, meds);
		k.brick(-51, 45 * s, 51, 8, 1, 5, T.green, label('<icon>pills</>', 6)).brick(-51, 45 * s, 46, 8, 1, 2, T.black, label('MEDS', 2.6));
		// the gun rack
		const guns = { components: interact('Guns') };
		const plate = (label, size) => ({ components: [...interact('Guns'), ...decal(label, size, s)] });
		k.brick(-27, 42 * s, 44, 9, 2, 9, T.woodDark, guns).brick(-27, 42 * s, 62, 9, 2, 1, T.iron, guns);
		k.brick(-27, 45 * s, 51, 8, 1, 5, T.armor, plate('<icon>gun</>', 6)).brick(-27, 45 * s, 46, 8, 1, 2, T.black, plate('GUNS', 2.6));
	}
	k.hatch(51, 40, 47);
	k.brick(0, 0, 46, 2, 36, 16, T.woodDark);
	// logs in the back
	const logs = [[-27, 54], [-9, 54], [9, 54], [27, 54], [-18, 71], [0, 71], [18, 71], [-9, 88], [9, 88]];
	logs.forEach(([y, z], i) => {
		const [x, half] = [-47 + (i % 3) - 1, 41 - (i % 2)];
		k.roll('x', x, y, z, 8, half, [C.bark, [84, 58, 40], [106, 74, 48]][i % 3]).roll('x', x + half + 1, y, z, 6, 1, T.woodPale);
	});
	// ore in front
	k.brick(47, 0, 46, 44, 35, 11, C.stoneDark);
	[14, 36, 58, 80].forEach((x, i) =>
		[-22, 0, 22].forEach((y, j) => {
			const color = [C.stoneDark, T.gun, [150, 88, 52], C.stoneDark, [104, 106, 110]][(i * 2 + j * 3) % 5];
			k.p[(i + j) % 3 ? 'dome' : 'cone'](x, y, 68, [10, 10, 10, 10], 10 + 4 * ((i * 3 + j) % 3) + (j === 1 ? 6 : 0), color);
		})
	);
}

function crafter(k) {
	k.flatbed();
	// the workshop, a boxcar body over the back half, with an open bay on each side
	const track = part => ({ components: interact(part) });
	[46, 58, 70, 82].forEach((z, i) => {
		const rows = [
			[[-90, 5], [-75, 10], [-25, 10], [-10, 5]],
			[[-85, 10], [-70, 5], [-30, 5], [-15, 10]],
			[[-90, 5], [-75, 10], [-25, 10], [-10, 5]],
			[[-90, 5], [-65, 20], [-25, 20]],
		];
		for (const [x, hx] of rows[i]) k.brick(x, 0, z, hx, 40, 6, i % 2 ? T.boxcar : T.boxcarDark);
	});
	k.brick(-50, 0, 46, 15, 20, 18, T.black, track('Track'));
	for (const s of SIDES) {
		// the track that is ready, stacked in the bay: the server shows as many layers as there are
		for (let i = 0; i < 6; i++) {
			const [z, part] = [46 + 6 * i, { visibility: false, ...track(`Track${i + 1}`) }];
			for (const x of [-60, -50, -40]) k.brick(x, 30 * s, z, 3, 9, 1, T.woodPale, part);
			for (const y of [24, 36]) k.brick(-50, y * s, z + 2, 14, 1, 2, T.steel, { ...METAL, ...part });
		}
		for (const x of [-66, -34]) k.brick(x, 41 * s, 46, 1, 1, 18, T.lamp, { ...GLOW, ...track('Track') });
		k.brick(-50, 41 * s, 83, 20, 1, 5, T.black, {
			components: [...interact('Track'), ...decal('TAKE TRACK', 3.8, s)],
		});
	}
	k.hatch(-19, 40, 54);
	k.hatch(-81, 40, 54, 'Crafting', 'gears', 'SPEED', [52, 92, 146]);
	// where the server points players to finished track
	nameTag(k.p, -50, 0, 190, 34, true);
	k.roof(-50, 94, 45, T.iron).post(-80, 30, 100, 118, 3, T.black).post(-80, 30, 118, 120, 5, T.black);
	// the tool rack on the open deck
	for (const x of [8, 44, 80]) k.brick(x, 0, 46, 2, 3, 24, T.woodDark);
	k.brick(44, 0, 94, 40, 5, 2, T.wood);
	const board = (x, name, color) => {
		const o = { components: interact(name) };
		k.brick(x, 0, 50, 15, 1, 20, T.woodDark, o);
		for (const s of SIDES) {
			k.plate(s > 0 ? '+y' : '-y', x, 3 * s, 50, 15, 20, color, o);
			k.model(name.toLowerCase(), x, 7 * s, 48, s > 0 ? 0 : 180);
		}
	};
	board(26, 'Axe', T.oxide);
	board(62, 'Pickaxe', [112, 116, 120]);
	// a barrel and an anvil on a stump
	k.post(88, 24, 46, 66, 7, T.wood).post(88, 24, 66, 68, 6, T.iron);
	k.post(88, -22, 46, 56, 7, T.woodDark).brick(88, -22, 56, 4, 4, 1, T.gun).brick(88, -22, 58, 2, 2, 2, T.gun).brick(88, -22, 62, 3, 8, 2, T.gun, METAL);
}

function turret(k) {
	k.flatbed();
	// a riveted hull with sloped ends
	for (const z of [46, 58]) for (const x of z === 46 ? [-60, -20, 20, 60] : [-70, -40, 0, 40, 70]) {
		const hx = z === 58 && Math.abs(x) === 70 ? 10 : 20;
		k.brick(x, 0, z, hx, 35, 6, z === 46 ? T.armorDark : T.armor);
	}
	for (const s of SIDES) {
		k.slope(86 * s, 0, 46, 6, 35, 12, T.armor, s > 0 ? 0 : 2);
		for (const x of [-42, 42]) k.plate(s > 0 ? '+y' : '-y', x, 37 * s, 48, 35, 10, T.armor);
		k.brick(0, 36 * s, 58, 5, 1, 2, T.black);
	}
	k.hatch(51, 39, 46);
	// The turret, its gun, and a machine gun beside it. The server turns it.
	k.p.bearing(-5, 0, 70, p => {
		const t = new Kit(p, k.use.components);
		t.post(0, 0, 0, 2, 28, T.black).post(0, 0, 2, 22, 26, T.armor).post(0, 0, 22, 24, 24, T.armorDark);
		t.post(-9, 10, 24, 30, 8, T.armor).post(-9, 10, 30, 32, 6, T.armorDark).post(11, -10, 24, 26, 6, T.armorDark).post(-15, -12, 24, 54, 1, T.black);
		t.brick(-32, 0, 6, 6, 16, 6, T.armorDark).brick(31, 0, 4, 5, 13, 8, T.armor);
		t.roll('x', 42, 0, 12, 6, 6, T.armorDark).roll('x', 71, 0, 12, 4, 23, T.gun).roll('x', 98, 0, 12, 6, 4, T.gun).roll('x', 103, 0, 12, 3, 1, T.black);
		t.roll('x', 43, 10, 12, 1, 7, T.black);
	});
	// ammunition boxes and a hatch
	k.brick(-62, -14, 70, 9, 6, 4, T.armorDark).brick(-62, 2, 70, 9, 6, 5, T.woodDark).post(-62, 22, 70, 72, 7, T.armorDark);
}

// Two powder rooms with a workbench between them, where the bombs that are ready lie.
function bomb(k) {
	k.flatbed();
	for (const e of [-1, 1]) {
		for (const [z, color] of [[46, T.boxcarDark], [58, T.boxcar], [70, T.boxcarDark]]) k.brick(65 * e, 0, z, 30, 40, 6, color);
		k.roof(65 * e, 82, 30, T.iron);
		for (const s of SIDES) {
			for (const x of [38, 92]) k.brick(x * e, 41 * s, 46, 2, 1, 18, T.iron);
		}
		// a painted band on the ends that face the bench
		k.brick(34 * e, 0, 70, 1, 38, 4, T.hazard);
		for (const y of [-28, -10, 8, 26]) k.brick(32 * e, y, 70, 1, 4, 4, T.black);
	}
	for (const s of SIDES) {
		k.brick(-65, 41 * s, 50, 13, 1, 14, T.oxide);
		k.brick(-65, 43 * s, 57, 8, 1, 8, T.black, {
			components: [...interact(NAMES.bomb), ...decal('<icon>bomb</>', 7, s)],
		});
	}
	k.hatch(65, 40, 52);
	// the bench, its tools, and the bombs on it
	for (const x of [-26, 26]) k.brick(x, 0, 46, 2, 20, 8, T.woodDark);
	k.brick(0, 0, 62, 32, 24, 2, T.wood).brick(0, 0, 66, 30, 2, 1, T.iron);
	k.brick(-24, 15, 66, 5, 5, 3, T.gun, METAL).brick(24, -15, 66, 4, 6, 2, T.armorDark);
	[-16, 0, 16].forEach((x, i) => k.model(`goods${i + 1}`, x, 0, 74));
	// powder kegs under it
	for (const [x, y] of [[-12, 10], [4, -10], [14, 10]]) k.post(x, y, 46, 58, 6, T.wood).post(x, y, 58, 60, 5, T.iron);
	k.post(-80, 26, 88, 108, 3, T.black).post(-80, 26, 108, 110, 5, T.black);
}

// A generator that feeds a round electromagnet on a crane.
function magnet(k) {
	k.flatbed();
	for (const [z, color] of [[46, T.armorDark], [58, T.armor], [70, T.armorDark]]) k.brick(-65, 0, z, 30, 35, 6, color);
	k.brick(-65, 0, 82, 32, 37, 1, T.iron);
	for (const s of SIDES) {
		for (const z of [52, 58, 64, 70]) k.brick(-82, 36 * s, z, 9, 1, 2, T.black);
	}
	k.hatch(-50, 35, 50);
	k.post(-80, 18, 84, 104, 4, T.black).post(-80, 18, 104, 106, 6, T.black);
	for (const x of [-69, -47]) k.roll('x', x, -12, 95, 10, 5, T.gun);
	k.roll('x', -58, -12, 95, 11, 6, T.copper, METAL);
	// the mast, its boom, and the cable
	const stripe = i => (i % 2 ? T.black : T.hazard);
	k.brick(-20, 0, 46, 10, 15, 6, T.iron);
	for (let i = 0; i < 8; i++) k.brick(-20, 0, 58 + 10 * i, 5, 5, 5, stripe(i));
	for (let i = 0; i < 9; i++) k.brick(-26 + 10 * i, 0, 138, 5, 5, 4, stripe(i));
	k.post(44, 0, 112, 138, 2, T.steel, METAL);
	// the magnet over a heap of scrap
	k.post(44, 0, 108, 112, 10, T.iron).post(44, 0, 96, 108, 26, T.oxide).post(44, 0, 92, 96, 28, T.gun, METAL).post(44, 0, 90, 92, 20, T.copper, METAL);
	k.brick(44, 0, 46, 34, 32, 3, T.gun);
	[[24, -16, 10], [46, 2, 14], [66, -16, 12], [24, 20, 10], [66, 20, 14]].forEach(([x, y, h], i) =>
		k.p[i % 2 ? 'cone' : 'dome'](x, y, 52, [10, 10, 10, 10], h, i % 3 ? T.steel : T.copper)
	);
	for (const s of SIDES) k.brick(44, 33 * s, 46, 36, 1, 6, T.hazard).brick(88, 20 * s, 46, 5, 10, 5, T.armorDark);
}

// A hospital car with an open counter in the middle, where the kits that are ready lie.
function medic(k) {
	k.flatbed();
	for (const e of [-1, 1]) {
		[46, 58, 70, 82].forEach((z, i) => k.brick(65 * e, 0, z, 30, 40, 6, i % 2 ? T.cream : T.creamDark));
		for (const s of SIDES) k.brick(92 * e, 41 * s, 46, 2, 1, 24, T.iron);
		// a red band on the ends that face the counter
		k.brick(34 * e, 0, 82, 1, 38, 4, T.cross);
	}
	for (const s of SIDES) {
		// the red cross
		k.brick(-65, 41 * s, 50, 5, 1, 18, T.cross);
		for (const x of [-76, -54]) k.brick(x, 41 * s, 62, 6, 1, 6, T.cross);
	}
	k.brick(0, 0, 46, 30, 20, 8, T.creamDark).brick(0, 0, 62, 32, 24, 2, T.iron);
	k.brick(0, 0, 90, 14, 5, 2, T.lamp, GLOW);
	[-20, 0, 20].forEach((x, i) => k.model(`goods${i + 1}`, x, 0, 72));
	k.hatch(65, 40, 52);
	k.roof(0, 94, 95, T.iron).post(70, 26, 100, 116, 4, T.black).post(70, 26, 116, 118, 6, T.black);
}

// An armored tub around a tall mount, whose seat looks over the wagons beside it. The ammo box in front of
// the seat is in reach from there, and the one on the side from the ground.
function minigun(k) {
	k.flatbed();
	for (const [z, color] of [[46, T.armorDark], [58, T.armor]]) {
		for (const s of SIDES) {
			for (const x of [-60, -20, 20, 60]) k.brick(x, 35 * s, z, 20, 5, 6, color);
		}
	}
	for (const e of SIDES) k.brick(85 * e, 0, 46, 5, 40, 6, T.armor).brick(85 * e, 0, 58, 1, 38, 2, T.hazard);
	k.post(0, 0, 46, 54, 30, T.black).post(0, 0, 54, 106, 12, T.gun, METAL);
	// narrower than the seat, which would be hidden from the ground
	k.brick(0, 0, 106, 5, 5, 4, T.armorDark);
	k.p.part('B_Seat', 0, 0, 114, 11, T.oxide, {
		// it looks to the side by itself, and this turns it to the front
		rotation: 3,
		half: [10, 10, 11],
		components: [
			{
				type: 'Component_Internal_Seat',
				// the view turns freely, and the hands are free for the gun
				data: { SeatMode: 2, bAllowHeldItems: true, bAllowNearbyInteraction: true, bHiddenInteraction: true },
			},
		],
	});
	// ammunition boxes and the belt out of one of them
	k.brick(56, -14, 46, 14, 8, 6, T.armor).brick(56, 6, 46, 14, 8, 5, T.woodDark).brick(54, -14, 58, 9, 6, 3, T.brass, METAL);
	k.brick(-56, 12, 46, 14, 10, 6, T.armor).brick(-56, -12, 46, 12, 8, 4, T.armorDark).roll('y', -56, 12, 64, 6, 8, T.gun, METAL);
	k.brick(36, -14, 60, 6, 3, 1, T.brass, METAL);
	const ammo = { components: interact('Ammo') };
	const sign = (label, size, face) => ({ components: [...interact('Ammo'), ...decal(label, size, face)] });
	// an arm holds the box in front
	k.brick(36, 0, 98, 24, 5, 4, T.gun);
	k.brick(45, 0, 106, 15, 10, 4, T.iron, ammo).brick(45, 0, 114, 10, 10, 8, T.armor, ammo);
	k.brick(45, 0, 130, 9, 9, 1, T.black, { components: [...interact('Ammo'), ...top('<icon>crosshairs</>', 14)] });
	for (const s of SIDES) {
		k.brick(0, 42 * s, 46, 10, 2, 10, T.armorDark, ammo).brick(0, 42 * s, 66, 10, 2, 1, T.iron, ammo);
		k.brick(0, 45 * s, 54, 8, 1, 5, T.armor, sign('<icon>crosshairs</>', 6, s)).brick(0, 45 * s, 48, 8, 1, 2, T.black, sign('AMMO', 2.6, s));
	}
	k.hatch(-40, 40, 46, 'Upgrade', 'recycle', 'SAVER').hatch(40, 40, 46, 'Damage', 'burst', 'DAMAGE');
}

// A generator that feeds a tall coil of copper, whose top the lightning comes from.
function tesla(k) {
	k.flatbed();
	k.brick(-60, 0, 46, 30, 35, 12, T.armorDark).brick(-60, 0, 70, 32, 37, 1, T.iron);
	k.post(-78, 18, 72, 92, 4, T.black).post(-78, 18, 92, 94, 6, T.black);
	for (const x of [-66, -46]) k.roll('x', x, -12, 83, 10, 5, T.gun);
	k.roll('x', -56, -12, 83, 11, 5, T.copper, METAL);
	k.hatch(-44, 35, 46);
	for (const s of SIDES)
		k.brick(-75, 36 * s, 48, 9, 1, 9, T.black, { components: [...interact(NAMES.tesla), ...decal('<icon>bolt</>', 12, s)] });
	k.brick(-17, 0, 46, 12, 4, 3, T.copper, METAL);
	k.post(32, 0, 46, 54, 34, T.black).post(32, 0, 54, 62, 26, T.gun);
	for (let i = 0; i < 7; i++) k.post(32, 0, 62 + 8 * i, 66 + 8 * i, 14, T.copper, METAL).post(32, 0, 66 + 8 * i, 70 + 8 * i, 11, T.black);
	k.post(32, 0, 118, 122, 18, T.steel, METAL).post(32, 0, 122, 130, 25, T.steel, METAL).post(32, 0, 130, 134, 18, T.steel, METAL);
	k.post(32, 0, 134, 142, 7, [120, 220, 255], GLOW);
	for (const s of SIDES) k.brick(32, 37 * s, 46, 40, 1, 5, T.hazard).brick(87, 24 * s, 46, 5, 10, 5, T.armorDark);
}

// A brakeman's caboose, with a big brake wheel on each platform.
function brake(k) {
	k.flatbed();
	[46, 58, 70, 82].forEach((z, i) => k.brick(0, 0, z, 50, 36, 6, i % 2 ? T.oxide : T.boxcarDark));
	for (const s of SIDES) {
		for (const x of [-32, 32]) k.brick(x, 37 * s, 70, 9, 1, 8, T.lamp, GLOW);
		k.brick(0, 37 * s, 68, 12, 1, 12, T.black, { components: [...interact(NAMES.brake), ...decal('<icon>hand</>', 15, s)] });
		k.brick(0, 37 * s, 58, 14, 1, 4, T.black, { components: [...interact(NAMES.brake), ...decal('BRAKE', 6, s)] });
		// the platforms at the ends
		k.post(75 * s, 0, 46, 84, 3, T.iron).post(75 * s, 0, 84, 88, 18, T.oxide).post(75 * s, 0, 88, 90, 5, T.iron);
		for (const y of [-36, 36]) k.brick(92 * s, y, 46, 2, 2, 14, T.iron);
		k.brick(92 * s, 0, 74, 2, 38, 1, T.iron);
	}
	k.hatch(34, 36, 46);
	k.roof(0, 94, 55, T.iron).brick(0, 0, 102, 20, 8, 6, T.boxcarDark).brick(0, 0, 114, 22, 10, 1, T.iron).post(-40, 26, 102, 122, 3, T.black);
}

// Two hoppers with a gearbox between them that turns what is in one into the other.
function converter(k) {
	k.flatbed();
	for (const e of SIDES) {
		k.brick(60 * e, 0, 46, 30, 34, 16, e < 0 ? T.wood : T.armorDark).brick(60 * e, 0, 78, 32, 36, 1, T.iron);
		for (const y of [-34, 34]) k.brick(60 * e, y, 80, 32, 2, 3, T.iron);
		for (const x of [30, 90]) k.brick(x * e, 0, 80, 2, 32, 3, T.iron);
	}
	[-20, 0, 20].forEach((y, i) => k.roll('x', -60, y, 88, 8, 26, i % 2 ? C.bark : [84, 58, 40]));
	[[46, -18], [46, 14], [70, -14], [70, 18]].forEach(([x, y], i) =>
		k.p[i % 2 ? 'cone' : 'dome'](x, y, 80, [10, 10, 10, 10], 12 + 2 * i, [C.stoneDark, [150, 88, 52], T.gun, [104, 106, 110]][i])
	);
	k.brick(0, 0, 46, 27, 30, 22, T.oxide).brick(0, 0, 90, 24, 26, 2, T.iron).post(0, 0, 94, 112, 6, T.black).post(0, 0, 112, 114, 8, T.black);
	for (const s of SIDES)
		k.roll('y', -8, 32 * s, 64, 14, 2, T.steel, METAL).roll('y', 15, 32 * s, 76, 8, 2, T.copper, METAL).roll('y', -8, 35 * s, 64, 4, 1, T.black);
	k.hatch(-76, 34, 48, 'ToWood', 'tree', 'TO WOOD', [84, 120, 60]).hatch(76, 34, 48, 'ToOre', 'gem', 'TO ORE', [150, 88, 52]).hatch(46, 34, 48);
}

// A vault with a round door, and the press that stamps the coins.
function mint(k) {
	k.flatbed();
	[46, 60, 74, 88].forEach((z, i) => k.brick(-58, 0, z, 32, 36, i < 3 ? 7 : 5, i % 2 ? T.armor : T.armorDark));
	k.brick(-58, 0, 98, 34, 38, 1, T.gold, METAL);
	for (const s of SIDES) {
		k.roll('y', -70, 38 * s, 72, 16, 2, T.steel, METAL).roll('y', -70, 41 * s, 72, 6, 1, T.gold, METAL);
		k.brick(38, 29 * s, 47, 14, 1, 5, T.black, { components: [...interact(NAMES.mint), ...decal('<icon>coins</> MINT', 6, s)] });
	}
	k.hatch(-38, 36, 60);
	k.brick(38, 0, 46, 30, 28, 6, T.iron).post(38, 0, 58, 62, 14, T.gold, METAL);
	for (const x of [16, 60]) for (const y of [-20, 20]) k.post(x, y, 58, 100, 4, T.steel, METAL);
	k.brick(38, 0, 100, 28, 28, 5, T.oxide).post(38, 0, 76, 100, 8, T.steel, METAL).post(38, 0, 72, 76, 13, T.gun, METAL);
	[[-26, 14], [-9, 22], [9, 10], [26, 18]].forEach(([y, h]) => k.post(82, y, 46, 46 + h, 7, T.gold, METAL));
}

// A press in a heavy frame between two bins of what it made: bound logs behind, and bricks of ore in front.
function compactor(k) {
	k.flatbed();
	k.brick(0, 0, 46, 28, 32, 12, T.iron).brick(0, 0, 70, 20, 24, 4, T.gun, METAL);
	for (const x of [-24, 24]) for (const y of [-28, 28]) k.post(x, y, 70, 112, 4, T.steel, METAL);
	k.brick(0, 0, 112, 30, 34, 5, T.oxide).post(0, 0, 90, 112, 9, T.steel, METAL).brick(0, 0, 82, 20, 24, 4, T.gun, METAL);
	k.post(0, 0, 122, 128, 12, T.iron);
	for (const e of SIDES) {
		k.brick(62 * e, 0, 46, 30, 34, 2, T.iron);
		for (const y of [-34, 34]) k.brick(62 * e, y, 50, 30, 2, 7, T.armorDark);
		for (const x of [34, 90]) k.brick(x * e, 0, 50, 2, 32, 7, T.armorDark);
		for (const x of [49, 75]) for (const y of [-16, 16]) {
			const color = e < 0 ? C.bark : C.stoneDark;
			k.brick(x * e, y, 50, 12, 14, 12, color);
			for (const b of [-7, 7]) k.brick(x * e + b, y, 74, 1, 14, 1, e < 0 ? T.steel : [150, 88, 52]);
		}
	}
	k.hatch(-62, 36, 46, 'BlockWood', 'tree', 'TAKE', [84, 120, 60]).hatch(62, 36, 46, 'BlockOre', 'gem', 'TAKE', [150, 88, 52]).hatch(0, 32, 48);
}

// A golden parlor car to ride in: a door in the middle of each side, with three seats on either side of it that
// face the aisle.
function passenger(k) {
	k.flatbed();
	const glass = { ...GLASS, components: interact(NAMES.passenger) };
	k.brick(0, 0, 46, 91, 14, 1, T.rose);
	for (const s of SIDES) {
		// three steps up from the running board, each 3 plates tall, which players can walk up
		[T.woodDark, T.wood, T.woodDark].forEach((color, i) => k.brick(0, (55 - 5 * i) * s, 14 + 12 * i, 15, 15 - 5 * i, 6, color));
		for (const e of SIDES) {
			// a side of the door: the panel, three windows with curtains, and the wall above them
			k.brick(56 * e, 38 * s, 46, 38, 2, 10, T.gold, METAL).brick(56 * e, 41 * s, 64, 38, 1, 1, T.goldPale, METAL);
			k.brick(56 * e, 41 * s, 48, 30, 1, 6, T.rose, {
				components: [...interact(NAMES.passenger), ...decal(e * s > 0 ? '<icon>crown</> PASSENGER' : 'PRINCESS <icon>crown</>', 7, s)],
			});
			for (const x of [20, 44, 68, 92]) k.brick(x * e, 38 * s, 66, 2, 2, 20, T.goldPale, METAL);
			for (const x of [32, 56, 80]) {
				k.brick(x * e, 38 * s, 66, 10, 1, 20, C.glass, glass);
				for (const c of [-8, 8]) k.brick(x * e + c, 35 * s, 72, 2, 1, 17, T.rose);
				k.brick(x * e, 35 * s, 106, 10, 1, 2, T.rose);
			}
			k.brick(56 * e, 38 * s, 106, 38, 2, 9, T.gold, METAL);
			// the bench: a gold base, a seat for each window, and arms between them
			k.brick(56 * e, 25 * s, 46, 36, 10, 4, T.goldDark, METAL);
			for (const x of [32, 56, 80])
				k.p.part('B_Seat', x * e, 24 * s, 54, 11, T.gold, {
					...METAL,
					// everyone looks at those across the aisle
					rotation: s > 0 ? 2 : 0,
					half: [10, 10, 11],
					components: [{ type: 'Component_Internal_Seat', data: { SeatMode: 2, bAllowHeldItems: true, bAllowNearbyInteraction: true } }],
				});
			for (const x of [44, 68]) k.brick(x * e, 24 * s, 54, 1, 9, 9, T.goldDark, METAL);
			k.brick(17 * e, 39 * s, 46, 1, 3, 36, T.goldPale, METAL);
		}
		k.brick(0, 38 * s, 118, 18, 2, 3, T.goldPale, METAL);
		k.brick(0, 41 * s, 119, 7, 1, 5, T.rose, { components: [...interact(NAMES.passenger), ...decal('<icon>heart</>', 11, s)] });
		// the ends
		k.brick(93 * s, 0, 46, 1, 36, 10, T.gold, METAL).brick(93 * s, 0, 66, 1, 36, 20, C.glass, glass).brick(93 * s, 0, 106, 1, 36, 9, T.gold, METAL);
	}
	k.roof(0, 124, 95, T.goldDark, METAL).brick(0, 0, 132, 90, 3, 2, T.goldPale, METAL);
	for (const x of [-60, 0, 60])
		k.post(x, 0, 118, 124, 3, T.gold, METAL).post(x, 0, 114, 118, 9, T.gold, METAL).post(x, 0, 110, 114, 7, T.lamp, GLOW);
	for (const e of SIDES) k.post(84 * e, 0, 136, 144, 5, T.gold, METAL);
}

// A jukebox as big as a house, with the same front on both sides, between two dance floors with speakers.
function dj(k) {
	k.flatbed();
	const MID = 98;
	const use = name => ({ components: interact(name) });
	// A panel with a round top, r wide on each side of the middle, from z up. Ramps make the curve. color takes
	// how far up a part is, 0 to 1.
	const panel = (y, hy, z, r, color, o) => {
		const even = n => 2 * Math.round(n / 2);
		const top = MID + r - z;
		const low = MID - z;
		for (let i = 0; i < 4; i++) {
			const [a, b] = [even((low * i) / 4), even((low * (i + 1)) / 4)];
			k.brick(0, y, z + a, r, hy, (b - a) / 2, color(a / top), o);
		}
		const STEPS = 7;
		const at = i => [even(r * Math.cos((i / STEPS) * (Math.PI / 2))), even(r * Math.sin((i / STEPS) * (Math.PI / 2)))];
		for (let i = 0; i < STEPS; i++) {
			const [x0, z0] = at(i);
			const [x1, z1] = at(i + 1);
			const [up, side, c] = [(z1 - z0) / 2, (x0 - x1) / 2, color((low + z0) / top)];
			if (up <= 0) continue;
			if (x1 > 0) k.brick(0, y, MID + z0, x1, hy, up, c, o);
			if (side > 0) k.slope(x1 + side, y, MID + z0, side, hy, up, c, 0, o).slope(-x1 - side, y, MID + z0, side, hy, up, c, 2, o);
		}
	};
	const neon = t => T.neon[Math.min(Math.floor(t * T.neon.length), T.neon.length - 1)];
	// the cabinet, and on each side its front, where every layer stands out a bit more
	k.brick(0, 0, 46, 50, 38, 2, T.gold, METAL);
	panel(0, 22, 50, 48, () => T.cherry, {});
	for (const s of SIDES) {
		const y = 22 * s;
		panel(y + 1 * s, 1, 50, 48, () => T.goldPale, METAL);
		panel(y + 4 * s, 2, 50, 44, neon, GLOW);
		panel(y + 7 * s, 1, 50, 36, () => T.steel, METAL);
		panel(y + 9 * s, 1, 50, 32, () => T.cherryDark, {});
		// a record on its turntable, the arm, and the lamp over it
		const f = y + 10 * s;
		k.roll('y', 0, f + 1 * s, 104, 19, 1, T.black);
		k.roll('y', 0, f + 3 * s, 104, 7, 1, T.neon[2], GLOW).roll('y', 0, f + 5 * s, 104, 2, 1, T.goldPale, METAL);
		k.brick(24, f + 1 * s, 96, 2, 1, 10, T.steel, METAL).brick(17, f + 3 * s, 114, 9, 1, 1, T.steel, METAL);
		k.brick(0, f + 1 * s, 124, 9, 1, 1, T.lamp, GLOW);
		// the titles, and the buttons under them
		k.brick(0, f + 1 * s, 74, 32, 1, 5, T.black, use('Song'));
		for (const x of [-24, -8, 8, 24])
			for (const z of [75, 80]) k.brick(x, f + 3 * s, z, 7, 1, 1, z === 75 ? T.cream : T.neon[0], z === 75 ? use('Song') : { ...GLOW, ...use('Song') });
		const button = (x, name, icon, color) => {
			k.brick(x, f + 1 * s, 62, 9, 1, 5, T.gun, { ...METAL, ...use(name) });
			k.brick(x, f + 3 * s, 63, 8, 1, 4, color, { components: [...interact(name), ...decal(`<icon>${icon}</>`, 4, s)] });
		};
		button(-20 * s, 'Power', 'power-off', [168, 30, 34]);
		button(0, 'Song', 'forward-step', [46, 104, 170]);
		button(20 * s, 'BuySong', 'circle-up', T.gold);
		// the grille
		k.brick(0, f + 1 * s, 50, 32, 1, 5, T.neon[2], GLOW);
		for (const x of [-28, -20, -12, -4, 4, 12, 20, 28]) k.brick(x, f + 3 * s, 50, 1, 1, 5, T.goldPale, METAL);
	}
	// what plays the songs, which the server picks
	k.p.shape('PB_DefaultMicroBrick', 14, 0, 146, 1, 1, 1, T.black, 0, {
		visibility: false,
		collision: false,
		components: [
			{
				type: 'Component_AudioEmitter',
				data: {
					AudioDescriptor: k.p.asset('BrickAudioDescriptor', 'BA_Machines_Metal_Mechanical_Rail_1'),
					bEnabled: false,
					VolumeMultiplier: 0.6,
					FadeInTime: 0.3,
					FadeOutTime: 0.3,
					InnerRadius: 700,
					MaxDistance: 5000,
				},
			},
		],
	});
	for (const e of SIDES) {
		// the dance floor
		for (const [i, x] of [60, 80].entries())
			for (const [j, y] of [-30, -10, 10, 30].entries())
				k.brick(x * e, y, 46, 10, 10, 1, (i + j) % 2 ? T.neon[(i + j * 2 + (e > 0 ? 1 : 4)) % 6] : T.black, (i + j) % 2 ? GLOW : {});
		// the speakers in its corners
		for (const s of SIDES) {
			const [x, y] = [82 * e, 28 * s];
			k.brick(x, y, 48, 12, 10, 24, T.black);
			k.roll('y', x, y + 11 * s, 61, 9, 1, T.gun).roll('y', x, y + 13 * s, 61, 5, 1, T.steel, METAL);
			k.roll('y', x, y + 11 * s, 83, 8, 1, T.gun).roll('y', x, y + 13 * s, 83, 4, 1, T.steel, METAL);
			k.brick(x, y, 96, 12, 10, 1, T.neon[e > 0 ? 3 : 5], GLOW);
		}
	}
}

const BUILD = { engine, storage, crafter, turret, bomb, magnet, medic, minigun, tesla, brake, converter, mint, compactor, passenger, dj };
const NAMES = {
	engine: 'Engine',
	storage: 'Storage',
	crafter: 'Crafter',
	turret: 'Turret',
	bomb: 'Bombs',
	magnet: 'Magnet',
	medic: 'Medicine',
	minigun: 'Minigun',
	tesla: 'Tesla',
	brake: 'Brake',
	converter: 'Converter',
	mint: 'Mint',
	compactor: 'Compactor',
	passenger: 'Princess',
	dj: 'DJ',
};

export const WAGONS = Object.keys(BUILD);

export function buildWagon(p, name) {
	const k = new Kit(p, interact(NAMES[name]));
	BUILD[name](k);
	k.boards();
}

const CRATES = {
	storage: [T.woodPale, k => k.brick(-4, -6, 34, 18, 5, 2, T.wood).brick(2, 6, 34, 16, 5, 2, T.woodDark)],
	crafter: [T.oxide, k => k.brick(0, 0, 34, 10, 6, 4, T.oxide).brick(0, 0, 42, 6, 1, 1, T.steel, METAL)],
	turret: [T.armor, k => k.brick(-9, 0, 34, 6, 10, 5, T.armor).brick(8, 0, 34, 6, 10, 5, T.armorDark)],
	bomb: [T.hazard, k => k.post(-10, 0, 34, 46, 7, T.wood).post(-10, 0, 46, 48, 6, T.iron).brick(9, 0, 34, 8, 12, 4, T.oxide)],
	medic: [T.cream, k => k.brick(0, 0, 34, 12, 8, 6, T.cream).brick(0, 0, 46, 6, 2, 1, T.cross)],
	minigun: [T.gun, k => k.roll('x', 0, 4, 41, 7, 17, T.gun, METAL).brick(0, -12, 34, 12, 5, 4, T.armor)],
	tesla: [T.copper, k => k.post(0, 0, 34, 46, 7, T.copper, METAL).post(0, 0, 46, 52, 12, T.steel, METAL)],
	mint: [T.gold, k => k.post(-9, 0, 34, 44, 8, T.gold, METAL).post(9, 4, 34, 40, 8, T.gold, METAL)],
	brake: [T.oxide, k => k.post(0, 0, 34, 38, 16, T.oxide).post(0, 0, 38, 42, 4, T.iron)],
	passenger: [T.rose, k => k.brick(0, 0, 34, 10, 10, 5, T.gold, METAL).brick(0, -8, 44, 10, 2, 6, T.goldPale, METAL)],
	dj: [T.cherry, k => k.brick(0, 0, 34, 14, 8, 3, T.cherry).roll('y', 0, 0, 48, 8, 2, T.black)],
	compactor: [T.gun, k => k.brick(-11, 0, 34, 9, 10, 6, C.bark).brick(11, 0, 34, 9, 10, 6, C.stoneDark)],
	converter: [T.steel, k => k.brick(-12, 0, 34, 9, 12, 5, T.wood).brick(12, 0, 34, 9, 12, 5, C.stoneDark)],
	magnet: [T.copper, k => k.post(0, 0, 34, 42, 14, T.oxide).post(0, 0, 42, 44, 6, T.copper, METAL)],
};

// Builds the shipping crate a found wagon comes in, with a painted tag and some of its load on top.
export function buildCrate(p, name) {
	const k = new Kit(p, interact());
	const [tag, load] = CRATES[name];
	k.brick(0, 0, 4, 24, 19, 13, T.wood).brick(0, 0, 30, 25, 20, 2, T.woodPale);
	for (const s of SIDES) {
		k.brick(0, 14 * s, 0, 25, 3, 2, T.woodDark).brick(25 * s, 0, 14, 1, 19, 2, T.iron);
		for (const x of [-20, 20]) k.brick(x, 20 * s, 4, 3, 1, 13, T.woodDark);
		k.brick(0, 20 * s, 11, 10, 1, 6, tag);
	}
	load(k);
}
