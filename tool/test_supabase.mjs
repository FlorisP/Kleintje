import { PGlite } from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'

const directory = new URL('../supabase/migrations/', import.meta.url)
const migrations = fs.readdirSync(directory).sort()
assert.ok(migrations.length > 0)
const versions = new Set()
for (const file of migrations) {
  assert.match(file, /^\d{14}_[a-z][a-z0-9_]*\.sql$/)
  const version = file.slice(0, 14)
  assert.ok(!versions.has(version), 'Dubbele migratieversie ' + version)
  versions.add(version)
}

async function database() {
  const db = new PGlite()
  // Alleen de Supabase Auth-onderdelen die het dagboek gebruikt.
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create table auth.users(id uuid primary key);
    create function auth.uid() returns uuid language sql
      as $$select current_setting('app.who')::uuid$$;
    insert into auth.users select gen_random_uuid() from generate_series(1,5);
    create schema andere_app;
    create table andere_app.families(id int primary key);
    insert into andere_app.families values(42);
  `)
  return db
}

async function definition(db) {
  const query = async sql => (await db.query(sql)).rows
  assert.deepEqual(await query('select * from andere_app.families'), [{id: 42}])
  assert.equal((await query("select to_regnamespace('reintje_private') as old"))[0].old, null)
  assert.equal((await query("select to_regprocedure('public.reintje_sync(text,jsonb)') as old"))[0].old, null)
  const tables = await query(`
    select relname,relrowsecurity,relacl::text from pg_class
    where relnamespace='kleintje_private'::regnamespace and relkind='r' order by 1`)
  assert.ok(tables.length >= 3 && tables.every(t => t.relrowsecurity))
  return {
    tables,
    columns: await query(`select table_name,column_name,data_type,is_nullable,column_default
      from information_schema.columns where table_schema='kleintje_private' order by 1,2`),
    constraints: await query(`select conname,pg_get_constraintdef(oid) from pg_constraint
      where connamespace='kleintje_private'::regnamespace order by 1,2`),
    indexes: await query(`select indexdef from pg_indexes where schemaname='kleintje_private' order by 1`),
    functions: await query(`select pg_get_functiondef(oid),proacl::text from pg_proc
      where pronamespace='kleintje_private'::regnamespace or oid='public.kleintje_sync(text,jsonb)'::regprocedure order by 1`)
  }
}

const fresh = await database()
const setup = fs.readFileSync(new URL('../kleintje.sql', import.meta.url),'utf8')
await fresh.exec(setup)
await fresh.exec(setup)
const expected = await definition(fresh)
await fresh.close()

const db = await database()
for (const file of migrations) {
  const sql = fs.readFileSync(new URL(file, directory), 'utf8')
  assert.ok(sql.trim(), 'Lege migratie: ' + file)
  await db.transaction(tx => tx.exec(sql))
  console.log('OK', file)
}
assert.deepEqual(await definition(db), expected, 'Werk kleintje.sql en de migraties samen bij')
await db.exec('set role anon')
await assert.rejects(db.query("select public.kleintje_sync('read')"), /permission denied/)
await db.exec('reset role')
const people = (await db.query('select * from auth.users')).rows
const as=async (i)=>db.exec("reset role; set role authenticated; set app.who='"+people[i].id+"'")
const call=async (op,x={})=>(await db.query("select public.kleintje_sync($1,$2) as res",[op,JSON.stringify(x)])).rows[0].res
await as(0)
await assert.rejects(db.query('select * from kleintje_private.families'))
let log={entries:[{at:'2020-01-01T00:00:00Z',kind:'wet',ml:0}],note:'privé',stock:[{}],goal:150}
await call('create',{log})
const parent=await call('invite',{role:'parent'})
const guest=await call('invite',{role:'guest'})
await as(1); await call('join',parent)
assert.equal((await call('read')).role,'parent')
await call('write',{log,revision:0})
await assert.rejects(call('write',{log,revision:0}),/conflict/)
await as(2); await assert.rejects(call('join',parent),/bad_invite/)
await call('join',guest)
const view=(await call('read')).log
assert.equal(view.entries.length,0);assert.equal(view.note,'')
await assert.rejects(call('delete'),/forbidden/)
view.made = new Date().toISOString()
view.pickedMl = 120
await call('write',{log:view,revision:1})
await as(1)
assert.equal((await call('read')).log.pickedMl,120)
await as(2)
view.entries.push({at:new Date().toISOString(),kind:'milk',ml:35,pickedMl:120,made:view.made})
view.made = null
delete view.pickedMl
await call('write',{log:view,revision:2})
for (const [i,kind] of ['dry','food','medicine'].entries()) {
  view.entries.push({at:new Date().toISOString(),kind,ml:0,info:{note:'Test'}})
  await call('write',{log:view,revision:3+i})
}
await as(0)
const finished=(await call('read')).log
assert.equal(finished.pickedMl,null)
assert.equal(finished.entries.length,5)
assert.equal(finished.entries[1].ml,35)
assert.equal(finished.entries[1].pickedMl,120)
assert.equal((await call('read',{revision:6})).unchanged,true)
await call('revoke'); await as(1);await assert.rejects(call('read'),/no_access/)
await as(0);await call('delete');await assert.rejects(call('read'),/no_access/)
console.log('SQL tests passed')
await db.close()
