import { PGlite } from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db =new PGlite()
await db.exec(`create role anon; create role authenticated; create schema auth;create table auth.users(id uuid primary key); create function auth.uid() returns uuid language sql as $$select current_setting('app.who')::uuid$$;
insert into auth.users select gen_random_uuid() from generate_series(1,5);`)
const people=(await db.query('select * from auth.users')).rows
for(let i=0;i<2;i++)await db.exec(fs.readFileSync(new URL('../kleintje.sql',import.meta.url),'utf8'))
assert.equal((await db.query("select to_regprocedure('public.reintje_sync(text,jsonb)') as old_rpc")).rows[0].old_rpc,null)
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
await as(0)
const finished=(await call('read')).log
assert.equal(finished.pickedMl,null)
assert.equal(finished.entries.length,2)
assert.equal(finished.entries[1].ml,35)
assert.equal(finished.entries[1].pickedMl,120)
assert.equal((await call('read',{revision:3})).unchanged,true)
await call('revoke'); await as(1);await assert.rejects(call('read'),/no_access/)
await as(0);await call('delete');await assert.rejects(call('read'),/no_access/)
console.log('SQL tests passed')
await db.close()
