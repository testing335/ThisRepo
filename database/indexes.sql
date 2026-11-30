begin;
-- Cover foreign-key lookups, including role/history relations used by account
-- access, evidence holds and controlled retention. Never remove an index merely
-- because a fresh empty staging project has no usage statistics yet.
do $$
declare fk record; fields text;
begin
 for fk in
  select c.conrelid,c.conkey,c.conname,n.nspname,t.relname
  from pg_constraint c join pg_class t on t.oid=c.conrelid
  join pg_namespace n on n.oid=t.relnamespace
  where c.contype='f' and n.nspname='private'
   and not exists(select 1 from pg_index i where i.indrelid=t.oid
    and i.indisvalid and i.indpred is null
    and c.conkey=array(select key from unnest(i.indkey::smallint[]) with ordinality keys(key,position)
     where position<=cardinality(c.conkey) order by position))
 loop
  select string_agg(format('%I',a.attname),', ' order by k.position) into fields
  from unnest(fk.conkey) with ordinality k(attnum,position)
  join pg_attribute a on a.attrelid=fk.conrelid and a.attnum=k.attnum;
  execute format('create index if not exists %I on %I.%I (%s)',
   left(fk.conname,55)||'_idx',fk.nspname,fk.relname,fields);
 end loop;
end $$;
commit;
