const fs = require('fs');
const path = require('path');
const project = __dirname;
const src = path.join(project, 'src');
const dist = path.join(project, 'dist');
fs.rmSync(dist, { recursive: true, force: true });
fs.mkdirSync(dist, { recursive: true });
for (const name of fs.readdirSync(src)) {
  fs.cpSync(path.join(src, name), path.join(dist, name), { recursive: true });
}
console.log(`Built static app at ${dist}`);
