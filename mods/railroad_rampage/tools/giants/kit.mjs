// Builds one moving part as one grid, by the rules of real bricks: whole studs (10) and plates (4), nothing overlaps, and
// every brick touches another. Boxes are given by their ends: x0, x1, y0, y1, z0, z1.
export const T = { black: [24, 25, 27], iron: [42, 44, 47], gun: [62, 65, 69], steel: [118, 121, 124], green: [38, 52, 45], oxide: [104, 38, 30], oxideDark: [86, 31, 25], boxcar: [92, 50, 39], boxcarDark: [78, 42, 33], brass: [160, 126, 62], wood: [88, 68, 50], woodDark: [72, 56, 42], woodPale: [128, 102, 74], cream: [214, 206, 186], lamp: [255, 226, 170], fire: [255, 122, 34], hot: [255, 190, 80], red: [196, 34, 26] };
export const M = 'BMC_Metallic', GLOW = 'BMC_Glow';
const DIR = { '+x': [0, 1], '-x': [0, -1], '+y': [1, 1], '-y': [1, -1] };
export class Part {
	constructor(name, round) { this.name = name; this.round = round; this.list = []; }
	add(o) {
		const { lo, hi } = o;
		if (!lo.every((v, k) => Number.isInteger(v) && Number.isInteger(hi[k]) && hi[k] > v && (hi[k] - v) % 2 === 0)) throw new Error(`${this.name}: a brick from ${lo} to ${hi} isn't whole`);
		const hit = this.list.find(b => [0, 1, 2].every(k => b.lo[k] < hi[k] && lo[k] < b.hi[k]));
		if (hit) throw new Error(`${this.name}: ${o.kind} from ${lo} to ${hi} overlaps ${hit.kind} from ${hit.lo} to ${hit.hi}`);
		this.list.push(o); return this;
	}
	// a studded brick, or a smooth one when it's thinner than a stud or a plate
	b(x0, x1, y0, y1, z0, z1, color, mat, o = {}) {
		const studs = !o.smooth && (x1 - x0) % 10 === 0 && (y1 - y0) % 10 === 0 && (z1 - z0) % 4 === 0;
		return this.add({ kind: 'box', studs, up: 2, sign: 1, lo: [x0, y0, z0], hi: [x1, y1, z1], color, mat });
	}
	// the same on both sides of the middle line: y0 and y1 are of the left one
	both(x0, x1, y0, y1, z0, z1, color, mat, o) { return this.b(x0, x1, y0, y1, z0, z1, color, mat, o).b(x0, x1, -y1, -y0, z0, z1, color, mat, o); }
	// a plate on its side, whose studs look like rivets. at is where its back is, and it is 4 thick
	side(toward, at, a0, a1, z0, z1, color, mat) {
		if ((a1 - a0) % 10 || (z1 - z0) % 10) throw new Error(`${this.name}: a plate on its side of ${a1 - a0} by ${z1 - z0} isn't whole studs`);
		const [k, s] = DIR[toward], ends = s > 0 ? [at, at + 4] : [at - 4, at];
		return this.add({ kind: 'box', studs: true, up: k, sign: s, lo: k ? [a0, ends[0], z0] : [ends[0], a0, z0], hi: k ? [a1, ends[1], z1] : [ends[1], a1, z1], color, mat });
	}
	// a slope that goes down toward +x, +y, -x, or -y (0 to 3)
	slope(x0, x1, y0, y1, z0, z1, color, turn, mat) { return this.add({ kind: 'ramp', turn, lo: [x0, y0, z0], hi: [x1, y1, z1], color, mat }); }
	// a wheel, pipe, or lamp
	roll(axis, x, y, z, r, half, color, mat) { const h = axis === 'x' ? [half, r, r] : axis === 'y' ? [r, half, r] : [r, r, half], c = [x, y, z]; return this.add({ kind: 'pole', axis: 'xyz'.indexOf(axis), lo: c.map((v, k) => v - h[k]), hi: c.map((v, k) => v + h[k]), color, mat }); }
	// An eight-sided piece, with a flat side toward each axis: bricks, and a wedge at each of its four slanted corners. In one brick it
	// would also break as one.
	octo(axis, x, y, z, r, half, color, mat) {
		const k = 'xyz'.indexOf(axis), [u, v] = [(k + 1) % 3, (k + 2) % 3], c = [x, y, z];
		// how far each corner is cut, in whole studs where that is close enough
		let cut = Math.round(r * 0.586 / 10) * 10; if (Math.abs(cut - r * 0.586) > r * 0.06) cut = 2 * Math.round(r * 0.293);
		const box = (u0, u1, v0, v1) => {
			const lo = [], hi = []; [lo[k], hi[k], lo[u], hi[u], lo[v], hi[v]] = [c[k] - half, c[k] + half, c[u] + u0, c[u] + u1, c[v] + v0, c[v] + v1];
			this.b(lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], color, mat);
		};
		// the middle, in pieces no longer than about ten studs, and what is left on two sides of it
		const n = Math.max(1, 2 * Math.ceil((r / 50 - 1) / 2) + 1), ends = [-r]; for (let q = 1; q < n; q++) ends.push(2 * Math.round((-r + (2 * r * q) / n) / 2) + (r % 2)); ends.push(r);
		for (let q = 0; q < n; q++) box(ends[q], ends[q + 1], -(r - cut), r - cut);
		for (const s of [-1, 1]) { const [v0, v1] = s > 0 ? [r - cut, r] : [-r, -(r - cut)]; const m = (r - cut) % 2; if (r > 60) box(-(r - cut), m, v0, v1), box(m, r - cut, v0, v1); else box(-(r - cut), r - cut, v0, v1); }
		for (const a of [-1, 1]) for (const b of [-1, 1]) {
			const lo = [], hi = []; [lo[k], hi[k]] = [c[k] - half, c[k] + half];
			[lo[u], hi[u]] = a > 0 ? [c[u] + r - cut, c[u] + r] : [c[u] - r, c[u] - r + cut]; [lo[v], hi[v]] = b > 0 ? [c[v] + r - cut, c[v] + r] : [c[v] - r, c[v] - r + cut];
			this.add({ kind: 'wedge', axis: k, open: [a, b], lo, hi, color, mat });
		}
		return this;
	}
	pole(x, y, z0, z1, r, color, mat) { return this.roll('z', x, y, (z0 + z1) / 2, r, (z1 - z0) / 2, color, mat); }
	// An upright round mass, r around the middle. Brick-built, it has steps of a stud, and its courses cross each other, which ties
	// them together. Rolled, it is one drum, as the train's boiler.
	drum(z0, z1, r, color, o = {}) {
		if (this.round === 'octo') { const { x = 0, y = 0, mat, bands = 1 } = o, h = (z1 - z0) / bands; for (let n = 0; n < bands; n++) this.octo('z', x, y, z0 + h * (n + 0.5), r, h / 2, typeof color === 'function' ? color(n, 0) : color, mat); return this; }
		const { x = 0, y = 0, tall = 24, mat, wide = 20 } = o, pick = typeof color === 'function' ? color : () => color;
		if (this.round === 'rolled') return this.pole(x, y, z0, z1, r, pick(0, 0), mat);
		for (let z = z0, n = 0; z < z1; n++) {
			const top = Math.min(z + tall, z1);
			for (let a = -r, i = 0; a < r; a += wide, i++) {
				const mid = Math.abs(a + wide / 2), reach = Math.max(10, Math.round(Math.sqrt(Math.max(r * r - mid * mid, 0)) / 10) * 10);
				const cuts = [-reach]; for (let c = -reach + 60 + ((i + n) % 2) * 40; c < reach - 30; c += 100) cuts.push(c); cuts.push(reach);
				for (let c = 0; c + 1 < cuts.length; c++) { const col = pick(n, i + c); n % 2 ? this.b(x + a, x + a + wide, y + cuts[c], y + cuts[c + 1], z, top, col, mat) : this.b(x + cuts[c], x + cuts[c + 1], y + a, y + a + wide, z, top, col, mat); }
			}
			z = top;
		}
		return this;
	}
	// a wall of bricks in courses with staggered seams, between two corners
	wall(x0, x1, y0, y1, z0, z1, colors, o = {}) {
		const { tall = 12, long = 60, mat } = o, alongX = x1 - x0 >= y1 - y0, [s, e] = alongX ? [x0, x1] : [y0, y1];
		for (let z = z0, n = 0; z < z1; z += tall, n++) {
			const cuts = [s]; for (let c = s + (n % 2 ? long / 2 : long); c < e - 9; c += long) cuts.push(c); cuts.push(e);
			for (let i = 0; i + 1 < cuts.length; i++) { const c = colors[(n + i) % colors.length], top = Math.min(z + tall, z1); alongX ? this.b(cuts[i], cuts[i + 1], y0, y1, z, top, c, mat) : this.b(x0, x1, cuts[i], cuts[i + 1], z, top, c, mat); }
		}
		return this;
	}
	// throws unless all of it hangs together
	check() {
		const seen = new Set([0]), next = [0], L = this.list;
		while (next.length) { const a = L[next.pop()]; L.forEach((b, j) => { if (!seen.has(j) && [0, 1, 2].filter(k => a.lo[k] < b.hi[k] && b.lo[k] < a.hi[k]).length === 2 && [0, 1, 2].every(k => a.lo[k] <= b.hi[k] && b.lo[k] <= a.hi[k])) { seen.add(j); next.push(j); } }); }
		const off = L.filter((_, j) => !seen.has(j)); if (off.length) throw new Error(`${this.name}: ${off.length} loose bricks, such as ${off[0].kind} from ${off[0].lo} to ${off[0].hi}`);
		return this;
	}
}
