#!/usr/bin/env node
// Export the prototype's sample data (prototype/data.js, computed at load time) to JSON for the SwiftUI demo mode.
//   node scripts/export_prototype_data.js            write ios/App/DemoData/demo-data.json
//   node scripts/export_prototype_data.js --check    exit 1 if the committed file is stale
const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '..');
const src = fs.readFileSync(path.join(root, 'prototype', 'data.js'), 'utf8');
const g = {};
new Function('window', src)(g);
const { grade, ...data } = g.TL;                       // `grade` is a function; Swift has its own (and it is tested)
const out = JSON.stringify(data, null, 0) + '\n';
const target = path.join(root, 'ios', 'App', 'DemoData', 'demo-data.json');
if (process.argv.includes('--check')) {
  const same = fs.existsSync(target) && fs.readFileSync(target, 'utf8') === out;
  console.log(same ? 'demo data up to date' : 'demo data is stale: run node scripts/export_prototype_data.js');
  process.exit(same ? 0 : 1);
}
fs.writeFileSync(target, out);
console.log(`wrote ${path.relative(root, target)} (${Math.round(out.length / 1024)} KB)`);
