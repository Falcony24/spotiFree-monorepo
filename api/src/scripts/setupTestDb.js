// Provisions the isolated test database (spotify_test): creates it if missing,
// applies the table schema and minimal MusicBrainz fixtures used by the tests.
// Usage: npm run test:setup
import { Client } from 'pg';
import fs from 'fs';
import path from 'path';
import dotenv from 'dotenv';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
dotenv.config({ path: path.resolve(__dirname, '../../.env.test') });

const TEST_DB = process.env.DB_NAME || 'spotify_test';

const baseConfig = {
  host: process.env.DB_HOST || 'localhost',
  port: parseInt(process.env.DB_PORT || '5432', 10),
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
};

async function runSqlFile(client, filePath, { ignoreErrors = false } = {}) {
  const sql = fs.readFileSync(filePath, 'utf8')
    .split('\n')
    .filter(line => !line.trimStart().startsWith('\\')) // strip psql meta-commands
    .join('\n');
  try {
    await client.query(sql);
  } catch (err) {
    if (!ignoreErrors) throw err;
    console.warn(`Warning: ${path.basename(filePath)}: ${err.message}`);
  }
}

const admin = new Client({ ...baseConfig, database: 'postgres' });
await admin.connect();

const { rows } = await admin.query('SELECT 1 FROM pg_database WHERE datname = $1', [TEST_DB]);
if (rows.length) {
  console.log(`Dropping existing database ${TEST_DB}...`);
  await admin.query(`DROP DATABASE ${TEST_DB} WITH (FORCE)`);
}
console.log(`Creating database ${TEST_DB}...`);
await admin.query(`CREATE DATABASE ${TEST_DB}`);
await admin.end();

const db = new Client({ ...baseConfig, database: TEST_DB });
await db.connect();

const repoRoot = path.resolve(__dirname, '../../..');

console.log('Applying MusicBrainz schema...');
await runSqlFile(db, path.join(repoRoot, 'init-db', '01_create_tables.sql'));

console.log('Applying primary keys...');
await runSqlFile(db, path.join(repoRoot, 'init-db', '02_create_primary_keys.sql'), { ignoreErrors: true });

console.log('Applying foreign keys...');
await runSqlFile(db, path.join(repoRoot, 'init-db', '03_create_foreign_keys.sql'), { ignoreErrors: true });

console.log('Seeding fixtures...');
await runSqlFile(db, path.join(repoRoot, 'api', 'tests', 'fixtures', 'seed.sql'));

await db.end();
console.log('Test database ready.');
