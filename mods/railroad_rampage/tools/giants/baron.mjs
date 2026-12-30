// The Boiler Baron. Each moving part is one Part around its own joint, with limbs along +x.
import { Part, T, M, GLOW } from './kit.mjs';
const two = (a, b) => n => (n % 2 ? b : a);
// A leg or arm piece: a wheel at its own joint, an eight-sided beam in sections with collars between them, and two cheeks around the
// wheel of the next piece. w is half the width of its wheel, thick the radius of the beam, and next half the width of the next wheel.
function limb(p, L, r, w, next, colors, o = {}) {
	const { thick = w, gap = r + 10, trim = T.brass, plates = true } = o;
	p.roll('y', 0, 0, 0, r, w, T.gun, M);
	for (const q of [-1, 1]) p.roll('y', 0, q * (w + 2), 0, Math.round(r * 0.6), 2, trim, M).roll('y', 0, q * (w + 5), 0, Math.round(r * 0.25), 1, T.steel, M);
	const end = r + Math.floor((L - gap - r) / 10) * 10;
	p.octo('x', r + 5, 0, 0, Math.min(thick, 5 * Math.floor(r / 5)), 5, T.iron);
	const n = Math.max(1, Math.round((end - r - 10) / 70)); let x = r + 10;
	for (let i = 0; i < n; i++) {
		const to = i === n - 1 ? end : x + 2 * Math.round((end - r - 10) / n / 2), stop = i === n - 1 ? to : to - 6;
		p.octo('x', (x + stop) / 2, 0, 0, thick, (stop - x) / 2, colors[i % colors.length]);
		if (stop < to) p.roll('x', to - 3, 0, 0, Math.round(thick * 1.12), 3, trim, M);
		// a studded plate on its back, and a rod along each side
		const len = Math.floor((stop - x - 8) / 10) * 10, a = Math.round((x + stop - len) / 2);
		if (plates && len >= 20 && thick >= 25) p.b(a, a + len, -10, 10, thick, thick + 4, T.iron).slope(a - 4, a, -10, 10, thick, thick + 4, T.iron, 2).slope(a + len, a + len + 4, -10, 10, thick, thick + 4, T.iron, 0);
		x = to;
	}
	if (thick >= 20) {
		let e = Math.round(thick * 1.12) + 1; if ((e - thick) % 2) e++;
		const half = Math.floor((end - r - 30) / 2);
		for (const q of [-1, 1]) p.roll('x', end - 10 - half, q * (e + 4), 0, 4, half, T.steel, M).b(end - 20 - 2 * half + 10, end - 2 * half, ...(q > 0 ? [thick, e] : [-e, -thick]), -4, 4, T.gun);
	}
	if (next) {
		const y0 = next + 8, big = y0 + 10;
		p.b(end, end + 10, -big, big, -Math.min(thick, 24), Math.min(thick, 24), T.iron);
		// rounded cheeks, whose bolts are on the axle of the next wheel
		const reach = L - (end + 10);
		if (reach > 4) p.both(end + 10, end + 10 + 2 * Math.floor(reach / 2), y0, y0 + 10, -16, 16, T.iron);
		for (const q of [-1, 1]) p.slope(end, end + 10, q > 0 ? big - 16 : -big, q > 0 ? big : -big + 16, Math.min(thick, 24), Math.min(thick, 24) + 8, T.iron, 0);
	} else p.roll('x', end + 3, 0, 0, Math.round(thick * 1.12), 3, trim, M);
	return p;
}
export function baron(round) {
	const parts = {}, part = n => (parts[n] = new Part(n, round));
	const b = part('body');
	// hips: a buffer beam with two buffers
	b.b(-60, 60, -60, 60, 372, 396, T.iron).both(-50, 50, 60, 70, 376, 392, T.gun).b(-40, 40, -40, 40, 356, 372, T.gun);
	b.b(60, 70, -60, 60, 372, 396, T.oxide); for (const y of [-40, 40]) b.roll('x', 75, y, 384, 10, 5, T.steel, M);
	b.drum(396, 408, 90, T.iron).drum(408, 420, 115, T.gun);
	// the boiler, with brass hoops
	const R = 140, red = two(T.oxide, T.oxideDark);
	b.drum(420, 432, R + 10, T.brass, { mat: M }).drum(432, 552, R, red, { bands: 2 }).drum(552, 564, R + 10, T.brass, { mat: M }).drum(564, 684, R, red, { bands: 2 }).drum(684, 696, R + 10, T.brass, { mat: M }).drum(696, 704, 130, T.iron).drum(704, 712, 110, T.gun).drum(712, 720, 90, T.iron);
	// rivets on the hoops
	for (const z of [420, 552, 684]) for (let i = 0; i < 4; i++) for (const a of [-40, 0, 40]) { const q = i % 2 ? -1 : 1; if (i < 2) { if (z !== 420 || q < 0) b.roll('x', q * 152, a, z + 6, 4, 2, T.cream); } else if (z !== 684) b.roll('y', a, q * 152, z + 6, 4, 2, T.cream); }
	// the firebox: a glowing grate in a frame of bricks
	b.b(140, 160, -70, 70, 452, 464, T.iron).b(140, 160, -70, 70, 524, 536, T.iron).both(140, 160, 60, 70, 464, 524, T.iron).b(140, 146, -60, 60, 464, 524, T.fire, GLOW, { smooth: true });
	for (const y of [-40, -20, 0, 20, 40]) b.b(150, 156, y - 3, y + 3, 464, 524, T.black, M);
	b.slope(160, 190, -70, 70, 452, 464, T.gun, 0).slope(160, 180, -70, 70, 524, 536, T.iron, 0);
	
	// a gauge, and a number plate with studs for rivets
	b.roll('x', 145, 32, 624, 28, 5, T.brass, M).roll('x', 152, 32, 624, 22, 2, T.cream).b(154, 156, 31, 33, 624, 642, T.red, GLOW);
	b.side('+x', 140, -60, -10, 600, 650, T.brass, M).roll('x', 147, -35, 625, 14, 3, T.oxide);
	// chimneys at its back
	for (const y of [-60, 60]) b.b(-200, -150, y - 20, y + 20, 576, 600, T.iron).b(-150, -140, y - 20, y + 20, 576, 600, T.iron).pole(-175, y, 600, 780, 18, T.black).pole(-175, y, 780, 792, 24, T.iron).pole(-175, y, 792, 794, 16, T.fire, GLOW);
	// shoulders
	for (const q of [-1, 1]) { b.b(-40, 40, q > 0 ? 140 : -180, q > 0 ? 180 : -140, 648, 684, T.iron).slope(-40, 40, q > 0 ? 150 : -180, q > 0 ? 180 : -150, 696, 708, T.oxide, q > 0 ? 1 : 3).b(-40, 40, q > 0 ? 150 : -180, q > 0 ? 180 : -150, 684, 696, T.oxide); b.b(-30, 30, q > 0 ? 180 : -190, q > 0 ? 190 : -180, 648, 684, T.gun); }
	// the head: a cab with windows, a cowcatcher for a jaw, and a mustache
	b.b(-50, 60, -60, 60, 720, 744, T.iron).b(-50, 40, -60, 60, 744, 804, T.black);
	b.b(40, 60, -60, 60, 744, 756, T.black).b(40, 60, -60, 60, 792, 804, T.black).both(40, 60, 50, 60, 756, 792, T.black).b(40, 60, -10, 10, 756, 792, T.black);
	for (const y of [-30, 30]) b.roll('x', 50, y, 774, 18, 10, T.lamp, GLOW); b.slope(60, 90, -60, 60, 792, 804, T.black, 0);
	for (let i = -2; i <= 2; i++) b.slope(60, 100 - Math.abs(i) * 10, i * 20 - 8, i * 20 + 8, 720, 744, T.oxide, 0);
	b.both(60, 74, 0, 40, 740 + 4, 756, T.brass, M).both(60, 74, 40, 60, 748, 764, T.brass, M).both(60, 74, 60, 80, 756, 776, T.brass, M).both(60, 74, 80, 90, 768, 788, T.brass, M);
	// a curved roof for a brim, as on the cab of the engine, and a stovepipe on it
	b.b(-80, 80, -100, 100, 804, 812, T.black); for (const q of [-1, 1]) b.slope(-80, 80, q > 0 ? 70 : -100, q > 0 ? 100 : -70, 812, 820, T.black, q > 0 ? 1 : 3);
	b.b(-80, 80, -70, 70, 812, 820, T.iron).pole(0, 0, 820, 832, 68, T.brass, M).pole(0, 0, 832, 936, 60, T.black).pole(0, 0, 936, 948, 72, T.iron).pole(0, 0, 948, 950, 50, T.fire, GLOW);
	// a searchlight on its brim, which turns by itself
	b.b(80, 104, -6, 6, 804, 820, T.iron);
	part('lamp').roll('x', -2, 0, 0, 18, 14, T.brass, M).roll('x', 14, 0, 0, 15, 2, [255, 130, 30], GLOW).roll('x', -19, 0, 0, 10, 3, T.gun);
	const strong = [T.oxide, T.oxideDark], dark = [T.gun, T.iron];
	for (const s of ['right', 'left']) {
		limb(part(s + ' thigh'), 215, 40, 30, 36, strong, { thick: 35 }); limb(part(s + ' shin'), 200, 46, 36, 20, dark, { thick: 40, gap: 34 });
		// its ankle is 60 above the sole
		part(s + ' foot').roll('y', 0, 0, 0, 20, 20, T.brass, M).b(-30, 30, -30, 30, -36, -20, T.iron).slope(30, 60, -30, 30, -36, -20, T.iron, 0).slope(-50, -30, -30, 30, -36, -20, T.iron, 2)
			.b(-50, 60, -40, 40, -48, -36, T.oxide).slope(60, 90, -40, 40, -48, -36, T.oxide, 0).slope(-70, -50, -40, 40, -48, -36, T.oxide, 2).slope(-50, 60, 40, 60, -48, -36, T.oxideDark, 1).slope(-50, 60, -60, -40, -48, -36, T.oxideDark, 3)
			.b(-70, 90, -60, 60, -60, -48, T.gun).slope(90, 120, 24, 60, -60, -48, T.brass, 0, M).slope(90, 120, -60, -24, -60, -48, T.brass, 0, M).slope(90, 120, -18, 18, -60, -48, T.brass, 0, M);
		limb(part(s + ' arm'), 215, 35, 26, 32, strong, { thick: 30 }); limb(part(s + ' hand'), 235, 40, 32, 0, dark, { thick: 35, gap: 10 });
	}
	// a crane's grab: four fingers of bricks around a middle, in one piece
	const c = part('claw').octo('x', 10, 0, 0, 40, 10, T.gun).roll('x', 25, 0, 0, 50, 5, T.brass, M).octo('x', 35, 0, 0, 25, 5, T.iron);
	for (const [y, z] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
		// a knuckle, two sections, and a point
		const at = d => [y * d, z * d];
		c.octo('x', 45, ...at(40), 15, 15, T.gun, M).octo('x', 85, ...at(48), 15, 25, T.brass, M).roll('x', 113, ...at(44), 17, 3, T.steel, M).octo('x', 136, ...at(38), 10, 20, T.steel, M).roll('x', 166, ...at(30), 8, 10, T.cream).roll('x', 184, ...at(26), 5, 8, T.cream);
	}
	// a torn-up piece of track, held in a fist
	const t = part('track').b(-40, 40, -40, 40, -44, -8, T.gun).slope(40, 60, -40, 40, -44, -8, T.iron, 0).slope(-60, -40, -40, 40, -44, -8, T.iron, 2).b(-30, 50, -40, 40, -56, -44, T.iron);
	for (let x = -30, i = 0; x < 630; x += 40, i++) t.b(x, x + 20, -60 + (i % 3) * 5 - (i % 3 === 1 ? 5 : 0), 60, -8, 0, i % 2 ? T.wood : T.woodDark, undefined, { smooth: true });
	t.both(-40, 640, 30, 40, 0, 12, T.steel, M, { smooth: true }).both(20, 30, 40, 60, 0, 28, T.gun).b(20, 30, -40, 40, 12, 28, T.gun);
	return parts;
}
