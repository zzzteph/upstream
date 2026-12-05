// Renders the store trailer's overlays (run by make_trailer.sh): the phone
// bezel, the nameplate for the right side and one PNG per caption (all
// 1920x1080, transparent), and the end card's frames (30 a second).
//   node render_overlays.js <edit.json> <lang> <font file> <out dir>
// The nameplate is the web build's boot logo (bootLogo in web/shell.html), so
// it always matches the game; the font is the game's own (Open Sans ExtraBold).
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const [editFile, lang, fontFile, out] = process.argv.slice(2);
const edit = JSON.parse(fs.readFileSync(editFile, 'utf8'));
const text = edit.text[lang] || edit.text.en;
const root = path.join(__dirname, '..', '..');

const shell = fs.readFileSync(path.join(root, 'web', 'shell.html'), 'utf8');
const start = shell.indexOf('const bootLogo = (function () {');
const end = shell.indexOf('\n}());', start);
if (start < 0 || end < 0) throw new Error('bootLogo not found in web/shell.html');
// A setter, so a frame can show the nameplate at any point of its animation.
const logo = shell.slice(start, end + 6).replace('\t\tprogress: (p) => {',
	"\t\tset: (v) => { sweep = -1; shown = v; target = v; rule.setAttribute('x', TX); rule.setAttribute('width', TW * v); setNeedle(0.04 + 0.62 * v); },\n\t\tprogress: (p) => {");
if (!logo.includes('set: (v)')) throw new Error('bootLogo changed: update render_overlays.js');

const font = 'data:font/woff2;base64,' + fs.readFileSync(fontFile).toString('base64');
const html = fs.readFileSync(path.join(__dirname, 'overlay.html'), 'utf8').replace('/*FONT*/', font).replace('/*LOGO*/', logo);
fs.mkdirSync(out, { recursive: true });
const page_file = path.resolve(out, 'overlay.html');
fs.writeFileSync(page_file, html);

(async () => {
	const browser = await chromium.launch();
	const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
	const base = 'file://' + page_file;
	const shot = async (query, file) => {
		await page.goto(base + query);
		await page.evaluate(() => document.fonts.ready);
		await page.waitForTimeout(150);
		await page.screenshot({ path: path.join(out, file), omitBackground: true });
	};
	await shot('?m=bezel', 'bezel.png');
	await shot('?m=side', 'side.png');
	for (const [name] of edit.caps) await shot('?m=cap&t=' + encodeURIComponent(text.caps[name]), 'cap_' + name + '.png');
	await page.goto(base + '?m=end&t=' + encodeURIComponent(text.tagline));
	await page.evaluate(() => document.fonts.ready);
	for (let f = 0; f < edit.end_frames; f++) {
		await page.evaluate((n) => window.frame(n), f);
		await page.screenshot({ path: path.join(out, 'end_' + String(f).padStart(4, '0') + '.png') });
	}
	await browser.close();
})();
