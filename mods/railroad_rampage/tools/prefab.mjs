// Builds one prefab out of bricks. Sizes are half sizes in grid units: 10 is a stud, 4 a plate.

export const C = {
	bark: [97, 62, 36],
	barkPale: [205, 196, 178],
	leaf: [62, 124, 52],
	leafDark: [38, 92, 48],
	leafGold: [201, 138, 40],
	leafAmber: [222, 164, 58],
	char: [58, 50, 48],
	cactus: [82, 128, 66],
	stone: [120, 124, 130],
	stoneDark: [84, 88, 95],
	ore: [214, 126, 64],
	black: [34, 36, 40],
	iron: [70, 76, 84],
	red: [188, 44, 40],
	brass: [214, 168, 62],
	blue: [44, 96, 168],
	wood: [156, 108, 62],
	woodPale: [196, 150, 96],
	white: [236, 236, 230],
	glass: [150, 206, 230],
	yellow: [246, 200, 40],
	gold: [255, 188, 24],
	green: [70, 170, 80],
	bone: [226, 216, 190],
	purple: [118, 68, 150],
};

export class Prefab {
	// World is the class of that name from brs-js
	constructor(World) {
		this.w = new World();
		this.assets = [];
		this.boxes = [];
		this.turning = [];
	}
	put(brick) {
		return this.w.addBrick(brick, this.grid);
	}
	// A part that turns around an upright bearing, whose bottom is at (x, y, z). build gets a prefab
	// for its bricks, which are placed from that point.
	bearing(x, y, z, build) {
		const joint = this.put({
			asset: 'B_Joint_RigidBearing',
			position: [x, y, z + 1],
			color: C.black,
			indestructible: true,
			visibility: false,
			collision: false,
			components: [{ type: 'Component_Internal_RigidBearing', data: { SmoothTime: 0.2 } }],
		});
		const part = Object.assign(Object.create(Prefab.prototype), this, { boxes: [], turning: [] });
		part.grid = this.w.addBrickGrid({ location: { X: x, Y: y, Z: z } });
		this.w.addJoint(joint, part.grid);
		this.turning.push(part);
		build(part);
		return this;
	}
	asset(type, name) {
		const i = this.assets.findIndex(a => a.type === type && a.name === name);
		return i >= 0 ? i : this.assets.push({ type, name }) - 1;
	}
	// a box centered on (x, y) with its bottom at z
	box(x, y, z, hx, hy, hz, color, o = {}) {
		this.boxes.push({ at: [x, y, z + hz], half: [hx, hy, hz] });
		const exact = hx % 5 === 0 && hy % 5 === 0 && hz % 2 === 0;
		this.put({
			asset: o.asset ?? (exact ? 'PB_DefaultTile' : 'PB_DefaultMicroBrick'),
			size: [hx, hy, hz],
			position: [x, y, z + hz],
			color,
			material: o.material ?? 'BMC_Plastic',
			indestructible: true,
			components: o.components,
			direction: o.direction,
			rotation: o.rotation,
			visibility: o.visibility,
			collision: o.collision,
		});
		return this;
	}
	// a fixed-size brick; h is its half height. A turned one gives its half sizes as half.
	part(asset, x, y, z, h, color, o = {}) {
		const r = o.radius ?? 10;
		this.boxes.push({ at: [x, y, z + h], half: o.half ?? [r, r, h] });
		this.put({
			asset,
			position: [x, y, z + h],
			color,
			material: o.material ?? 'BMC_Plastic',
			indestructible: true,
			components: o.components,
			direction: o.direction,
			rotation: o.rotation,
			visibility: o.visibility,
			collision: o.collision,
		});
		return this;
	}
	// one procedural brick of any shape, like box; turn is quarter turns, and hx and hy are the
	// half sizes after the turn
	shape(asset, x, y, z, hx, hy, hz, color, turn = 0, o = {}) {
		if (![x, y, z, hx, hy, hz].every(Number.isInteger))
			throw new Error(`${asset} at ${x}, ${y}, ${z}: sizes and positions must be whole numbers`);
		const flip = turn % 2 === 1;
		this.boxes.push({ at: [x, y, z + hz], half: [hx, hy, hz] });
		this.put({
			asset,
			size: flip ? [hy, hx, hz] : [hx, hy, hz],
			position: [x, y, z + hz],
			color,
			material: o.material ?? 'BMC_Plastic',
			indestructible: true,
			rotation: turn,
			components: o.components,
			visibility: o.visibility,
			collision: o.collision,
		});
		return this;
	}
	// Four corner pieces that meet at a peak above (x, y). reach is how far the foot goes toward
	// +x, +y, -x, and -y, so an uneven one leans. color is one color, or one for each quarter.
	quarters(asset, x, y, z, reach, h, color) {
		const [px, py, nx, ny] = typeof reach === 'number' ? [reach, reach, reach, reach] : reach;
		const colors = Array.isArray(color[0]) ? color : [color, color, color, color];
		[[px, py], [-nx, py], [-nx, -ny], [px, -ny]].forEach(([a, b], i) =>
			this.shape(asset, x + a / 2, y + b / 2, z, Math.abs(a) / 2, Math.abs(b) / 2, h / 2, colors[i], i)
		);
		return this;
	}
	// a pyramid
	cone(x, y, z, reach, h, color) {
		return this.quarters('PB_DefaultMicroWedgeCorner', x, y, z, reach, h, color);
	}
	// a faceted dome with upright walls at its corners
	dome(x, y, z, reach, h, color) {
		return this.quarters('PB_DefaultMicroWedgeOuterCorner', x, y, z, reach, h, color);
	}
	// a pyramid with its top cut off: R wide at the foot and r at the top, from the middle
	taper(x, y, z, R, r, h, color) {
		const [mid, half] = [(R + r) / 2, (R - r) / 2];
		this.shape('PB_DefaultMicroBrick', x, y, z, r, r, h / 2, color);
		[[1, 1], [-1, 1], [-1, -1], [1, -1]].forEach(([a, b], i) =>
			this.shape('PB_DefaultMicroWedgeCorner', x + a * mid, y + b * mid, z, half, half, h / 2, color, i)
		);
		[[0, 1], [-1, 0], [0, -1], [1, 0]].forEach(([a, b], i) =>
			this.shape('PB_DefaultMicroRamp', x + a * mid, y + b * mid, z, a ? half : r, a ? r : half, h / 2, color, (i + 1) % 4)
		);
		return this;
	}
	pole(x, y, z, r, h, color) {
		return this.shape('PB_DefaultPole', x, y, z, r, r, h / 2, color);
	}
	// a cylinder on its side, centered on (x, y, z). half is half its length along axis
	roll(axis, x, y, z, r, half, color, o = {}) {
		this.boxes.push({ at: [x, y, z], half: axis === 'x' ? [half, r, r] : [r, half, r] });
		this.put({
			asset: 'PB_DefaultPole',
			size: [r, r, half],
			position: [x, y, z],
			color,
			material: o.material ?? 'BMC_Plastic',
			indestructible: true,
			direction: axis === 'x' ? 0 : 2,
			components: o.components,
		});
		return this;
	}
	// A studded brick on its side, with its bottom at z and its studs toward '+x', '-x', '+y', or
	// '-y'. half is half its length across, and thick is half of how far it stands out.
	sideways(toward, x, y, z, half, hz, thick, color, o = {}) {
		const alongX = toward[1] === 'x';
		this.boxes.push({ at: [x, y, z + hz], half: alongX ? [thick, half, hz] : [half, thick, hz] });
		this.put({
			asset: 'PB_DefaultBrick',
			size: [hz, half, thick],
			position: [x, y, z + hz],
			color,
			material: o.material ?? 'BMC_Plastic',
			indestructible: true,
			direction: ['+x', '-x', '+y', '-y'].indexOf(toward),
			components: o.components,
		});
		return this;
	}
	// One of the game's railroad wheels, held by a hidden joint: r is the radius of its tread, and
	// side is the side of the train it is on. A prefab with one can only be spawned: placing it
	// into the world's own grid crashes the game.
	wheel(x, y, z, r, side) {
		const turn = Math.SQRT1_2;
		this.boxes.push({ at: [x, y + side, z], half: [5, 1, 5] });
		const joint = this.put({
			asset: 'B_Joint_RigidBearing',
			position: [x, y + side, z],
			color: C.black,
			indestructible: true,
			visibility: false,
			collision: false,
			direction: side > 0 ? 2 : 3,
			components: [{ type: 'Component_Internal_RigidBearing', data: {} }],
		});
		const wheel = this.w.addEntity({
			type: 'Entity_Wheel_Railroad1',
			location: { X: x, Y: y, Z: z },
			rotation: { X: -turn * side, Y: 0, Z: 0, W: turn },
			// the last number is the material: 17 is metal, 51 glows, and 102 is plastic
			colors: Array(16).fill({ R: 112, G: 116, B: 121, A: 17 }),
			data: {
				CollisionChannels: 0,
				Scale: r / 12.7,
				MassScale: 0.1,
				BouyancyScale: 0,
				bEnableGravity: false,
				bUseNewMassCalculation: true,
				bReceivesDecals: true,
				bVisible: true,
			},
		});
		this.w.addJoint(joint, wheel);
		return this;
	}
	// an eight-sided pillar
	octo(x, y, z, r, h, color) {
		// the game leaves out one of any other width
		if (r % 5 !== 0) throw new Error(`PB_DefaultOcto ${r} wide: must be a multiple of 5`);
		return this.shape('PB_DefaultOcto', x, y, z, r, r, h / 2, color);
	}
	// the game drops a brick that overlaps another, so refuse to write one
	check(name) {
		for (let i = 0; i < this.boxes.length; i++)
			for (let j = 0; j < i; j++) {
				const [a, b] = [this.boxes[i], this.boxes[j]];
				if ([0, 1, 2].every(k => Math.abs(a.at[k] - b.at[k]) < a.half[k] + b.half[k]))
					throw new Error(`${name}: brick ${i + 1} overlaps brick ${j + 1}`);
			}
		for (const part of this.turning) part.check(`${name}, turning part`);
	}
	bytes(name) {
		this.check(name);
		this.w.makePrefab();
		return this.w.toBrz({ externalAssets: this.assets, bundle: { name } });
	}
}

// Lets players use a brick, without the game's own prompt: the server shows its own. The message names
// the part of a wagon a brick is, for the server, which clears it before anybody can read it.
export const interact = (message = '') => [
	{ type: 'Component_Interact', data: { Message: message, bHiddenInteraction: true } },
];

// A Font Awesome icon above a brick that always faces the player and shows through walls.
// An icon seen through walls, on a hidden brick, so that it stays straight above from any side.
const text = (icon, r, g, b) => [
	{
		type: 'Component_TextDisplay',
		data: {
			Text: `<icon>${icon}</>`,
			LineHeight: 30,
			Color: { R: r, G: g, B: b, A: 255 },
			OutlineWidth: 3,
			Billboard: 1,
			Material: 0,
			bForeground: true,
		},
	},
];

// Flat text on a brick's +y or -y side.
export const decal = (label, size, side) => [
	{
		type: 'Component_TextDisplay',
		data: {
			Text: label,
			LineHeight: size,
			Color: { R: 255, G: 255, B: 255, A: 255 },
			OutlineWidth: 3,
			OutlineColor: { R: 0, G: 0, B: 0, A: 255 },
			Face: side > 0 ? 2 : 3,
			Material: 0,
		},
	},
];

// Flat text on top of a brick, to read from behind it: from -x.
export const top = (label, size) => {
	const [text] = decal(label, size, 1);
	return [{ ...text, data: { ...text.data, Face: 4, Rotation: 1 } }];
};

export const marker = (p, x, y, z, icon, r, g, b) =>
	p.shape('PB_DefaultMicroBrick', x, y, z, 2, 2, 2, C.black, 0, {
		visibility: false,
		collision: false,
		components: text(icon, r, g, b),
	});

// A text the server fills in, which always faces the player, on a hidden brick.
export const nameTag = (p, x, y, z, size, throughWalls = false) =>
	p.shape('PB_DefaultMicroBrick', x, y, z, 2, 2, 2, C.black, 0, {
		visibility: false,
		collision: false,
		components: [
			{
				type: 'Component_TextDisplay',
				data: {
					Text: ' ',
					LineHeight: size,
					Color: { R: 255, G: 255, B: 255, A: 255 },
					OutlineWidth: 3,
					Billboard: 1,
					Material: 0,
					bForeground: throughWalls,
				},
			},
		],
	});
