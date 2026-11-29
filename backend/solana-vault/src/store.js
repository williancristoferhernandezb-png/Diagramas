// Almacén de documentos: todo vive en memoria (escala de una app pequeña) y cada
// escritura se persiste en Postgres (DATABASE_URL) o, si no hay base, en un archivo JSON.
// Las operaciones de dinero esperan a que la escritura termine antes de seguir.

const fs = require('fs');
const path = require('path');

class Store {
  constructor({ databaseUrl, filePath, log = console.log }) {
    this.databaseUrl = databaseUrl || '';
    this.filePath = filePath;
    this.log = log;
    this.cols = new Map(); // collection -> Map(id -> doc)
    this.pool = null;
    this._fileWrite = Promise.resolve();
    this._fileTimer = null;
  }

  get backend() {
    return this.pool ? 'postgres' : 'file';
  }

  async init() {
    if (this.databaseUrl) {
      const { Pool } = require('pg');
      const local = /localhost|127\.0\.0\.1|\/tmp|host=\//.test(this.databaseUrl);
      this.pool = new Pool({
        connectionString: this.databaseUrl,
        ssl: local ? false : { rejectUnauthorized: false },
        max: 4,
      });
      await this.pool.query(`
        create table if not exists sy_docs (
          collection text not null,
          id text not null,
          data jsonb not null,
          updated_at timestamptz not null default now(),
          primary key (collection, id)
        )`);
      const { rows } = await this.pool.query('select collection, id, data from sy_docs');
      for (const r of rows) this._map(r.collection).set(r.id, r.data);
      this.log('info', `Store: Postgres listo (${rows.length} documentos)`);
      return;
    }
    if (this.filePath && fs.existsSync(this.filePath)) {
      const raw = JSON.parse(fs.readFileSync(this.filePath, 'utf-8'));
      for (const [col, docs] of Object.entries(raw)) {
        for (const [id, doc] of Object.entries(docs)) this._map(col).set(id, doc);
      }
    }
    this.log('info', `Store: archivo ${this.filePath ? path.basename(this.filePath) : '(memoria)'} listo`);
  }

  _map(col) {
    if (!this.cols.has(col)) this.cols.set(col, new Map());
    return this.cols.get(col);
  }

  get(col, id) {
    return this._map(col).get(id) || null;
  }

  all(col) {
    return [...this._map(col).values()];
  }

  /** Guarda el documento. Devuelve una promesa que se cumple cuando quedó persistido. */
  save(col, id, doc) {
    this._map(col).set(id, doc);
    if (this.pool) {
      return this.pool
        .query(
          `insert into sy_docs (collection, id, data, updated_at) values ($1, $2, $3, now())
           on conflict (collection, id) do update set data = excluded.data, updated_at = now()`,
          [col, id, JSON.stringify(doc)],
        )
        .then(() => doc);
    }
    return this._writeFile().then(() => doc);
  }

  remove(col, id) {
    this._map(col).delete(id);
    if (this.pool) return this.pool.query('delete from sy_docs where collection = $1 and id = $2', [col, id]);
    return this._writeFile();
  }

  // Escritura atómica (tmp + rename), serializada para no pisar escrituras concurrentes.
  _writeFile() {
    if (!this.filePath) return Promise.resolve();
    this._fileWrite = this._fileWrite.then(() => {
      const out = {};
      for (const [col, docs] of this.cols) out[col] = Object.fromEntries(docs);
      const tmp = `${this.filePath}.tmp`;
      fs.writeFileSync(tmp, JSON.stringify(out));
      fs.renameSync(tmp, this.filePath);
    }).catch((e) => this.log('err', `Store: no se pudo escribir el archivo: ${e.message}`));
    return this._fileWrite;
  }
}

module.exports = { Store };
