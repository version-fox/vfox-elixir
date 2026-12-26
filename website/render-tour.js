/*
 * Copyright 2026 vfox-elixir contributors
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *   http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

"use strict";

// The Pages build renders both videos and the artwork before generating localized HTML.
const { createCanvas, Path2D } = require("@napi-rs/canvas");
const { spawn } = require("node:child_process");
const { music } = require("./music");
const { createHash } = require("node:crypto");
const { once } = require("node:events");
const { readFileSync, renameSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");
const { duration, steps } = require("./tour.json");

const assets = join(__dirname, "assets");
const source = createHash("sha256").update(readFileSync(join(__dirname, "tour.json"))).digest("hex");
const canvas = createCanvas(1280, 720);
const ctx = canvas.getContext("2d");
const fps = 24;

const mono = '"Menlo", "DejaVu Sans Mono", monospace';
const sans = '"Helvetica Neue", "DejaVu Sans", sans-serif';
const ease = n => 1 - (1 - Math.max(0, Math.min(n, 1))) ** 3;

function text(value, x, y, size, color, font = mono, weight = 500, limit = 1180 - x) {
  ctx.font = weight + " " + size + "px " + font;
  if (ctx.measureText(value).width > limit) throw Error("Line too long: " + value);
  ctx.fillStyle = color;
  ctx.fillText(value, x, y);
}

function rect(x, y, width, height, r, fill) {
  ctx.beginPath();
  ctx.roundRect(x, y, width, height, r);
  ctx.fillStyle = fill;
  ctx.fill();
}

function gradient(g, colors) {
  for (const [at, color] of colors) g.addColorStop(at, color);
  return g;
}

const ink = "#2b1449";
const lilac = "#cab3ff";

function artwork() {
  // Curved facets share a silhouette. The caustics are clipped into the glass.
  const art = createCanvas(960, 960);
  const g = art.getContext("2d");
  const drop = new Path2D("M559 63 C433 206 185 395 209 605 C225 803 448 904 618 801 C748 727 778 567 665 421 C573 303 505 212 559 63 Z");
  const coat = (path, colors, pts) => {
    g.fillStyle = gradient(g.createLinearGradient(...pts), colors);
    g.fill(new Path2D(path));
  };
  g.save();
  g.clip(drop);
  g.fillStyle = gradient(g.createLinearGradient(221, 235, 712, 655),
    [[0, "#51207c"], [.2, "#b597f3"], [.42, "#7841d0"], [.63, "#30104d"], [.89, "#7340bd"], [1, "#dbc5ff"]]);
  g.fillRect(0, 0, 960, 960);
  coat("M526 59 C275 422 671 508 737 734 L748 854 L415 865 C167 538 268 343 526 59",
    [[0, "#fff"], [.22, "#d3f6ff"], [.45, "#8560e8"], [.65, "#39166b"], [1, "#ffabeb"]], [300, 183, 588, 825]);
  coat("M571 17 C255 444 991 471 482 904 C727 408 157 597 571 17",
    [[0, "#fff5fc"], [.23, "#eeceff"], [.43, "#b46ff5"], [.73, "#5421a7"], [1, "#17064f"]], [436, 116, 700, 762]);
  coat("M542 117 C404 336 130 453 245 736 L470 876 C230 532 496 418 542 117",
    [[0, "#f1dafa"], [.37, "#cea3ff8c"], [.69, "#cbf5ffdf"], [1, "#7e56cf"]], [318, 229, 362, 801]);
  coat("M166 451 Q175 753 554 845 C400 842 170 799 166 451",
    [[0, "#3e1a81"], [.6, "#a680ff"], [1, "#eedcff"]], [208, 616, 479, 855]);
  coat("M512 93 C591 374 869 456 638 811 C757 541 410 408 512 93",
    [[0, "#d1ffff"], [.41, "#fcc3ff"], [.76, "#9e69fb72"], [1, "#ffd2ff"]], [512, 103, 674, 731]);
  coat("M198 462 Q367 882 724 556 C585 940 221 799 198 462",
    [[0, "#fff1f9"], [.19, "#ffbef8a0"], [.63, "#d599ff26"], [1, "#a1caff"]], [211, 491, 638, 778]);
  g.globalCompositeOperation = "screen";
  for (let i = 0; i < 23; i++) {
    g.beginPath();
    g.moveTo(551, 81);
    g.bezierCurveTo(248 - i * 5, 538, 652 + i * 4, 446, 476 - i, 869);
    g.strokeStyle = i % 8 === 0 ? "#ffe7f448" : "#f7eaff17";
    g.lineWidth = 1.5;
    g.stroke();
  }
  for (const [x, y, radius] of [[338, 530, 144], [564, 762, 109], [529, 224, 85]]) {
    g.fillStyle = gradient(g.createRadialGradient(x, y, 0, x, y, radius),
      [[0, "#fffcebce"], [.36, "#d5b4ff76"], [1, "#bd8eff00"]]);
    g.fillRect(x - radius, y - radius, radius * 2, radius * 2);
  }
  g.restore();
  g.lineWidth = 2;
  g.strokeStyle = "#ffffffce";
  g.stroke(drop);
  return art;
}

function pairing(art, time) {
  const sweep = ease(time / 1.45);
  ctx.save();
  ctx.translate(916 + (1 - sweep) * 165, 357);
  ctx.rotate((1 - sweep) * .22);
  // The rear arc passes behind the crystal. A bright dot orbits in front.
  for (const front of [false, true]) {
    ctx.save();
    ctx.rotate(-.29);
    ctx.lineWidth = front ? 3 : 2;
    ctx.strokeStyle = front ? "#fff8ffed" : "#9071dd69";
    ctx.beginPath();
    ctx.ellipse(0, 0, 316, 111, 0, front ? 0 : Math.PI, front ? Math.PI : 2 * Math.PI);
    ctx.stroke();
    const angle = (time * 1.75 + 3.16) % (2 * Math.PI);
    if (front === (Math.sin(angle) > 0)) {
      const x = Math.cos(angle) * 316, y = Math.sin(angle) * 111;
      const glow = gradient(ctx.createRadialGradient(x - 4, y - 6, 0, x, y, 17),
        [[0, "#ffede6"], [.5, "#e8567a"], [1, "#92153e"]]);
      rect(x - 17, y - 17, 34, 34, 17, glow);
    }
    ctx.restore();
    if (!front) ctx.drawImage(art, -362, -362 + 7 * Math.cos(2 * time), 724, 724);
  }
  ctx.restore();
}

function cover(art, time) {
  rect(0, 0, 1280, 720, 0, gradient(ctx.createLinearGradient(0, 0, 1280, 690),
    [[0, "#fffaff"], [.48, "#efe6ff"], [.77, "#c2b2ef"], [1, "#fde4fc"]]));
  pairing(art, time);
  ctx.save();
  ctx.translate(64 * (ease(time / .86) - 1), 0);
  text("vfox-elixir", 71, 121, 32, ink);
  text("Elixir", 57, 330, 176, ink, sans, 700);
  text("+ OTP", 64, 467, 131, "#6336a6", sans, 500);
  text("macOS   /   Bash", 74, 565, 29, ink);
  ctx.restore();
}

function chapter(art, index, elapsed) {
  const { title, commands, output } = steps[index];
  rect(0, 0, 1280, 720, 0, gradient(ctx.createLinearGradient(50, 468, 1010, 0),
    [[0, "#180e2b"], [.7, "#35205c"], [1, "#6b4794"]]));
  ctx.drawImage(art, 844, -62 + (1 - ease(elapsed / .8)) * 42, 533, 533);
  text("vfox-elixir   /   macOS", 78, 80, 29, lilac);
  text(title, 74, 193 - ease(elapsed / .5) * 13, 79, "#fff", sans, 700);
  rect(68, 229, 1144, 306, 26, "#fbecff69");
  rect(70, 231, 1140, 302, 24, "#1c112efa");
  let chars = Math.floor(Math.max(0, elapsed - .25) * 17);
  let y = 311;
  for (const [i, command] of commands.entries()) {
    if (chars < 0) break;
    if (!commands[i - 1]?.endsWith("\\")) text("$", 110, y, 41, lilac);
    const typed = command.slice(0, chars);
    text(typed, 152, y, 43, "#fff");
    if (chars < command.length) rect(154 + ctx.measureText(typed).width, y - 35, 6, 42, 1, lilac);
    chars -= command.length + 5;
    y += 62;
  }
  if (chars > 0) {
    ctx.globalAlpha = ease(chars / 5);
    for (const line of output) {
      text(line, 110, y + 12, 38, "#99edda");
      y += 55;
    }
    ctx.globalAlpha = 1;
  }
  const count = steps.length - 1;
  for (let i = 1; i <= count; i++) {
    const x = 83 + (i - 1) * 35;
    rect(x, 568, 17, 17, 9, i <= index ? "#eedbff" : "#785c95");
  }
  text(index + " / " + count, 1077, 587, 26, lilac);
}

// Show the poster and representative frames without a complete encode.
async function render() {
  const art = artwork();
  cover(art, 2.4);
  const poster = canvas.toBuffer("image/webp", 94);
  if (process.argv.includes("--preview")) {
    writeFileSync("cover.webp", poster);
    for (const [i, step] of steps.entries()) {
      if (i === 0) continue;
      const end = steps[i + 1]?.at ?? duration;
      chapter(art, i, end - step.at - 1);
      writeFileSync(step.id + ".webp", canvas.toBuffer("image/webp", 92));
    }
    return;
  }
  const temporary = ext => join(__dirname, "tour.partial." + ext);
  // Give every chapter a keyframe. A short first group helps the player start
  // while the rest of the video is still downloading.
  const keyframes = [0, 1, ...steps.slice(1).map(step => step.at)];
  const scoreHash = createHash("sha256").update(readFileSync(join(__dirname, "music.js"))).digest("hex");
  const track = music(duration, steps);
  const shared = [
    "-map", "0:v:0", "-map", "1:a:0",
    "-fflags", "+bitexact", "-pix_fmt", "yuv420p", "-g", String(5 * fps),
    "-force_key_frames", keyframes.join(","), "-metadata", "comment=tour.json:" + source + " music.js:" + scoreHash
  ];
  const encoder = spawn("ffmpeg", [
    "-loglevel", "error", "-y", "-f", "rawvideo", "-pixel_format", "rgba",
    "-video_size", "1280x720", "-framerate", String(fps), "-i", "-", ...track.input,
    ...shared, ...track.mp4, "-c:v", "libx264", "-threads", "4", "-profile:v", "high", "-level:v", "3.1",
    "-preset", "slow", "-crf", "19", "-movflags", "+faststart", temporary("mp4"),
    ...shared, ...track.webm, "-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0", "-row-mt", "1",
    "-threads", "4", "-cpu-used", "2",
    // Let browsers seek to a chapter before the full WebM has downloaded.
    "-cues_to_front", "1", temporary("webm")
  ], { stdio: ["pipe", "inherit", "inherit"] });
  encoder.once("close", track.remove);
  const done = once(encoder, "close");
  for (let frame = 0; frame < duration * fps; frame++) {
    const time = frame / fps;
    const index = steps.findLastIndex(step => step.at <= time);
    if (index === 0) cover(art, time);
    else chapter(art, index, time - steps[index].at);
    if (!encoder.stdin.write(canvas.data())) await once(encoder.stdin, "drain");
  }
  encoder.stdin.end();
  const [status] = await done;
  if (status !== 0) throw new Error("FFmpeg failed");
  for (const ext of ["mp4", "webm"]) renameSync(temporary(ext), join(assets, "tour." + ext));
  writeFileSync(join(assets, "tour.webp"), poster);
  writeFileSync(join(assets, "prism.webp"), art.toBuffer("image/webp", 93));
}

render().catch(error => { console.error(error); process.exitCode = 1; });
