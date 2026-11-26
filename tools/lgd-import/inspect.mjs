// Inspect LGD parquet files: columns + sample rows + Andhra Pradesh rows.
// Usage: node inspect.mjs <raw-data-dir>
import { asyncBufferFromFile, parquetReadObjects } from 'hyparquet';
import { compressors } from 'hyparquet-compressors';
import path from 'node:path';

const dir = process.argv[2];
const read = async (name) => parquetReadObjects({ file: await asyncBufferFromFile(path.join(dir, name + '.parquet')), compressors });

const show = (label, rows) => {
  console.log(`\n== ${label}: ${rows.length} rows; columns: ${Object.keys(rows[0] || {}).join(', ')}`);
  console.log(JSON.stringify(rows.slice(0, 2), (k, v) => (typeof v === 'bigint' ? Number(v) : v)));
};

const states = await read('states');
show('states', states);
const ap = states.filter((s) => JSON.stringify(s, (k, v) => (typeof v === 'bigint' ? Number(v) : v)).toLowerCase().includes('andhra'));
console.log('AP state rows:', JSON.stringify(ap, (k, v) => (typeof v === 'bigint' ? Number(v) : v)));

const districts = await read('districts');
show('districts', districts);
const subd = await read('subdistricts');
show('subdistricts', subd);
