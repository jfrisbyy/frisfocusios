\t on
\a
select json_build_object(
 'tables', (select json_agg(json_build_object('name', c.relname, 'kind', c.relkind, 'cols',
     (select json_agg(json_build_object('name', a.attname, 'type', t.typname, 'cat', t.typcategory,
        'elem', et.typname, 'notnull', a.attnotnull, 'hasdef', a.atthasdef, 'ident', a.attidentity <> '', 'gen', a.attgenerated <> '')
        order by a.attname)
      from pg_attribute a join pg_type t on t.oid = a.atttypid left join pg_type et on et.oid = t.typelem and t.typcategory = 'A'
      where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped)) order by c.relname)
   from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r','p','v','m')),
 'fks', (select json_agg(json_build_object('name', co.conname, 'table', c.relname,
     'cols', (select json_agg(a.attname order by k.ord) from unnest(co.conkey) with ordinality k(n, ord) join pg_attribute a on a.attrelid = co.conrelid and a.attnum = k.n),
     'ref', rc.relname, 'refschema', rc.relnamespace::regnamespace::text,
     'refcols', (select json_agg(a.attname order by k.ord) from unnest(co.confkey) with ordinality k(n, ord) join pg_attribute a on a.attrelid = co.confrelid and a.attnum = k.n),
     'onetoone', exists (select 1 from pg_index i where i.indrelid = co.conrelid and i.indisunique and (select array_agg(x order by x) from unnest(i.indkey::int2[]) x) = (select array_agg(x order by x) from unnest(co.conkey) x)))
     order by c.relname, co.conname)
   from pg_constraint co join pg_class c on c.oid = co.conrelid join pg_class rc on rc.oid = co.confrelid
   where co.contype = 'f' and c.relnamespace = 'public'::regnamespace),
 'enums', (select json_agg(json_build_object('name', t.typname, 'vals', (select json_agg(e.enumlabel order by e.enumsortorder) from pg_enum e where e.enumtypid = t.oid))) from pg_type t where t.typnamespace = 'public'::regnamespace and t.typtype = 'e'),
 'funcs', (select json_agg(json_build_object('name', p.proname, 'kind', p.prokind, 'retset', p.proretset,
     'ret', rt.typname, 'retcat', rt.typcategory, 'retelem', ret_e.typname, 'rettyptype', rt.typtype, 'retrel', rr.relname,
     'ndefaults', p.pronargdefaults,
     'args', (select json_agg(json_build_object('name', coalesce(p.proargnames[k.ord], ''), 'mode', coalesce(p.proargmodes[k.ord], 'i'),
                 'type', at.typname, 'cat', at.typcategory, 'elem', ae.typname) order by k.ord)
              from unnest(coalesce(p.proallargtypes, p.proargtypes::oid[])) with ordinality k(t, ord)
              join pg_type at on at.oid = k.t left join pg_type ae on ae.oid = at.typelem and at.typcategory = 'A'))
     order by p.proname, p.oid)
   from pg_proc p join pg_type rt on rt.oid = p.prorettype left join pg_type ret_e on ret_e.oid = rt.typelem and rt.typcategory = 'A'
   left join pg_class rr on rr.oid = rt.typrelid and rt.typtype = 'c'
   where p.pronamespace = 'public'::regnamespace)
);
do $$ begin assert true; end $$;
