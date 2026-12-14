// Chạy ELK (elkjs, ghim phiên bản trong tools/versions.yml): đọc đồ thị JSON từ stdin, in kết quả bố trí ra stdout.
import ELK from 'elkjs/lib/elk.bundled.js';
import fs from 'node:fs';

const graph = JSON.parse(fs.readFileSync(0, 'utf8'));
new ELK().layout(graph)
  .then((r) => process.stdout.write(JSON.stringify(r)))
  .catch((e) => { console.error(String(e && e.stack ? e.stack : e)); process.exit(2); });
