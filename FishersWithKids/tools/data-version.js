#!/usr/bin/env node
// The list the app reads to see which data files changed: <site>/data/version.json.
//   node tools/data-version.js <site folder>
// Run it in the site folder before uploading new data, and upload version.json
// with the files. Line endings are ignored, so a Windows checkout gives the same list.
'use strict';
const fs = require('fs'), path = require('path'), crypto = require('crypto');

function manifest(site) {
  const read = (f) => fs.readFileSync(path.join(site, 'data', f), 'utf8').replace(/\r\n/g, '\n');
  const index = JSON.parse(read('kids/index.json'));
  const files = ['kids/index.json', ...Object.keys(index.files).map((c) => `kids/${c}.json`),
    'kids-switches.json', 'hours.json', 'routes/routes.json', 'routes/pairs.json', 'routes/trails.json',
    'places.geojson', 'zips-in.txt'];
  if (fs.existsSync(path.join(site, 'data/kids/indy/camp.json'))) files.push('kids/indy/camp.json');
  const versions = {};
  for (const f of files) versions[f] = crypto.createHash('sha1').update(read(f)).digest('hex').slice(0, 8);
  return { built: index.built, files: versions };
}

module.exports = manifest;

if (require.main === module) {
  const site = process.argv[2];
  if (!site || !fs.existsSync(path.join(site, 'data/kids/index.json'))) {
    console.error('Usage: node tools/data-version.js <site folder with data/kids/index.json>');
    process.exit(1);
  }
  const out = manifest(site);
  fs.writeFileSync(path.join(site, 'data/version.json'), JSON.stringify(out, null, 1) + '\n');
  console.log(Object.keys(out.files).length + ' files, built ' + out.built);
}
