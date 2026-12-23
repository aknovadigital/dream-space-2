-- One line per fact that must survive a restore: row counts, permissions,
-- access rules, functions, triggers and indexes. Compared by backup-test.sh.
select line from (
  select 'rows '||n.nspname||'.'||c.relname||' '||
    (xpath('/row/n/text()', query_to_xml(format('select count(*) n from %I.%I', n.nspname, c.relname), false, true, '')))[1]::text as line
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where c.relkind in ('r','p') and (n.nspname='public' or (n.nspname='auth' and c.relname in ('users','identities','mfa_factors')))
  union all
  select 'rls '||c.relname||' '||c.relrowsecurity from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r'
  union all
  select 'grant '||c.relname||' '||case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end||' '||a.privilege_type
  from pg_class c, aclexplode(coalesce(c.relacl, acldefault(case c.relkind when 'S' then 's' else 'r' end::"char", c.relowner))) a
  where c.relnamespace='public'::regnamespace and c.relkind in ('r','v','m','p','S') and a.grantee<>c.relowner
  union all
  select 'colgrant '||c.relname||'.'||t.attname||' '||case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end||' '||a.privilege_type
  from pg_class c join pg_attribute t on t.attrelid=c.oid, aclexplode(t.attacl) a where c.relnamespace='public'::regnamespace
  union all
  select 'execute '||p.oid::regprocedure||' '||case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end
  from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
  where p.pronamespace='public'::regnamespace and a.grantee<>p.proowner
  union all
  select 'function '||p.oid::regprocedure||' '||md5(pg_get_functiondef(p.oid)) from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f'
  union all
  select 'policy '||tablename||' '||md5(concat_ws('|', policyname, permissive, roles::text, cmd, qual, with_check)) from pg_policies where schemaname='public'
  union all
  select 'view '||viewname||' '||md5(definition) from pg_views where schemaname='public'
  union all
  select 'trigger '||md5(pg_get_triggerdef(t.oid)) from pg_trigger t join pg_class c on c.oid=t.tgrelid where c.relnamespace='public'::regnamespace and not t.tgisinternal
  union all
  select 'index '||md5(indexdef) from pg_indexes where schemaname='public'
  union all
  select 'constraint '||conrelid::regclass||' '||md5(conname||pg_get_constraintdef(oid)) from pg_constraint where connamespace='public'::regnamespace
) x order by line collate "C";
