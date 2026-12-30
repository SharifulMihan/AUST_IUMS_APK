import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const frames = {
  10: 5355,
  '01a': 153,
  '01b': 326,
  '01c': 527,
  '02': 797,
  '03a': 1000,
  '03b': 1226,
  '03c': 1498,
  '03d': 1744,
  '03e': 1915,
  '04a': 2112,
  '04b': 2239,
  '04c': 2370,
  '04d': 2560,
  '05a': 2772,
  '05b': 2913,
  '05c': 3098,
  '05d': 3248,
  '06a': 3375,
  '06b': 3464,
  '06c': 3620,
  '06d': 3798,
  '06e': 3930,
  '06f': 4095,
  '07a': 4248,
  '07b': 4372,
  '08a': 4586,
  '08b': 4730,
  '09a': 4895,
  '09b': 5034,
  '09c': 5118,
};
const jobs = [];
const cli = 'node_modules/@remotion/cli/remotion-cli.js';
const bundle = '.tmp/studio';
const run = (args) =>
  new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [cli, ...args], { stdio: 'inherit', windowsHide: true });
    child.on('error', reject);
    child.on('exit', (code) => (code === 0 ? resolve() : reject(new Error('CLI failed: ' + args.join(' ')))));
  });
await run(['bundle', 'src/index.ts', '--out-dir=' + bundle, '--log=error']);
const requested = process.argv.slice(2);
for (const aspect of ['16x9', '9x16']) {
  mkdirSync('previews/' + aspect, { recursive: true });
  for (const [label, frame] of Object.entries(frames).sort((a, b) => a[1] - b[1])) {
    if (requested.length && !requested.includes(label)) continue;
    const file = `previews/${aspect}/${label.padStart(2, '0')}-${frame}.png`;
    jobs.push([aspect, frame, file]);
  }
}
async function worker() {
  while (jobs.length) {
    const [aspect, frame, file] = jobs.shift();
    console.log('Rendering ' + file);
    await run([
      'still',
      bundle,
      'AustIumsPromo-' + aspect + '-90s',
      file,
      '--frame=' + frame,
      '--image-format=png',
      '--overwrite',
      '--log=error',
    ]);
  }
}
await Promise.all([worker(), worker(), worker()]);
