// node tests/aim.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const src = readFileSync(new URL("../utils/scripts/aim.js", import.meta.url), "utf8").replace(".pragma library", "");
const { towards } = new Function(`${src}; return { towards };`)();
const p = (x, y) => ({ x, y });

// Bottom bar at y > 1000, tray icon at (1800, 1015), its card's bottom edge spans x 1500..1820 at y = 1000
const icon = p(1800, 1015);
const [a, b] = [p(1500, 1000), p(1820, 1000)];
assert.ok(towards(icon, p(1790, 1005), a, b), "up-left towards the card keeps it");
assert.ok(towards(icon, p(1800, 1008), a, b), "straight up keeps it");
assert.ok(!towards(icon, p(1780, 1015), a, b), "sliding along the bar switches");
assert.ok(!towards(icon, p(1790, 1020), a, b), "heading down/away switches");
assert.ok(!towards(icon, p(1830, 1005), a, b), "up-right past the card switches");
assert.ok(!towards(icon, icon, a, b), "no movement is no intent");
// The tip stays at the icon while aiming, so a slow diagonal's 1 px sideways step still counts from there
assert.ok(towards(icon, p(1789, 1006), a, b), "slow diagonal, checked from where the aim started");

// Left bar: card's left edge at x = 60 spans y 200..500, cursor in the bar at (20, 450)
assert.ok(towards(p(20, 450), p(30, 430), p(60, 200), p(60, 500)));
assert.ok(!towards(p(20, 450), p(20, 430), p(60, 200), p(60, 500)));

console.log("aim tests passed");
