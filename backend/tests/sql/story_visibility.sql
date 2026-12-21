-- Story visibility is block-aware in the table and in the stories bucket
-- (REQ-236). General stories: non-blocked friends only. Circle stories:
-- non-blocked members of that circle only (VISION.md §15: a block hides
-- content in shared circles, both people stay members).
--   sv-f  friend, not in the circle        sv-m  circle member, not a friend
--   sv-fm friend and circle member          sv-s  stranger
--   sv-bf friend who blocked the author     sv-bm member the author blocked
insert into public.profiles (id, name) values
  ('sv-a', 'Author'), ('sv-f', 'F'), ('sv-m', 'M'), ('sv-fm', 'FM'), ('sv-s', 'S'), ('sv-bf', 'BF'), ('sv-bm', 'BM');
insert into public.friendships (user_a, user_b)
  select least('sv-a', u), greatest('sv-a', u) from unnest(array['sv-f','sv-fm','sv-bf']) u;
insert into public.circles (id, owner_id, name) values ('d0000000-0000-0000-0000-000000000001', 'sv-a', 'Crew');
insert into public.circle_members (circle_id, user_id, role)
  select 'd0000000-0000-0000-0000-000000000001', u, case when u = 'sv-a' then 'owner' else 'member' end
  from unnest(array['sv-a','sv-m','sv-fm','sv-bm']) u
  on conflict do nothing;
insert into public.blocks (blocker_id, blocked_id) values ('sv-bf', 'sv-a'), ('sv-a', 'sv-bm');
insert into public.story_posts (id, author_id, caption, media_path, media_kind, circle_id) values
  ('d1000000-0000-0000-0000-000000000001', 'sv-a', 'general', 'sv-a/d1000000-0000-0000-0000-000000000001.jpg', 'photo', null),
  ('d1000000-0000-0000-0000-000000000002', 'sv-a', 'circle', 'sv-a/d1000000-0000-0000-0000-000000000002.jpg', 'photo',
   'd0000000-0000-0000-0000-000000000001');
insert into storage.objects (bucket_id, name, owner_id, metadata)
  select 'stories', media_path, 'sv-a', '{"size": 1000, "mimetype": "image/jpeg"}' from public.story_posts where author_id = 'sv-a';

do $$
declare
  r record;
  rows_seen text[];
  objs_seen text[];
begin
  for r in select * from (values
      ('sv-f',  array['general']),
      ('sv-m',  array['circle']),
      ('sv-fm', array['circle','general']),
      ('sv-s',  array[]::text[]),
      ('sv-bf', array[]::text[]),
      ('sv-bm', array[]::text[]),
      ('sv-a',  array['circle','general'])) v(who, want)
  loop
    perform public._test_as(r.who);
    select coalesce(array_agg(caption order by caption), '{}') into rows_seen
      from public.story_posts where author_id = 'sv-a';
    select coalesce(array_agg(p.caption order by p.caption), '{}') into objs_seen
      from storage.objects o
      join (values ('sv-a/d1000000-0000-0000-0000-000000000001.jpg', 'general'),
                   ('sv-a/d1000000-0000-0000-0000-000000000002.jpg', 'circle')) p(name, caption)
        on p.name = o.name
      where o.bucket_id = 'stories';
    reset role;
    assert rows_seen = r.want, format('%s sees story rows %s, want %s', r.who, rows_seen, r.want);
    assert objs_seen = r.want, format('%s sees story media %s, want %s', r.who, objs_seen, r.want);
  end loop;

  perform public._test_as(null);
  assert (select count(*) from public.story_posts) = 0, 'anon sees stories';
  assert (select count(*) from storage.objects where bucket_id = 'stories') = 0, 'anon sees story media';
  reset role;
end $$;
