-- Optional earned-task badge on synced stories
alter table story_posts add column if not exists attached_task_id uuid;

-- Seven fully-functional simulated test accounts
insert into profiles (id, email, name, username, avatar_url, bio, is_test) values
  ('test-maya',  'maya@test.frisfocus.app',  'Maya Torres',  'maya_runs',   'https://r2-pub.rork.com/generated-images/0ad2da66-ae51-4b04-95b2-88d9aa2e0cae.png', 'Trail runner chasing sunrises. Day by day.', true),
  ('test-eli',   'eli@test.frisfocus.app',   'Eli Brandt',   'eli_writes',  'https://r2-pub.rork.com/generated-images/7cee9099-fb74-4113-b4c2-6f512bfd3899.png', 'Three pages every morning. Coffee optional, pages mandatory.', true),
  ('test-sana',  'sana@test.frisfocus.app',  'Sana Patel',   'sana_flow',   'https://r2-pub.rork.com/generated-images/52ad0851-3f8a-4890-8bdc-fb12ce5a8c40.png', 'Slow mornings on purpose. Yoga, breath, tea.', true),
  ('test-cole',  'cole@test.frisfocus.app',  'Cole Jensen',  'cole_plunge', 'https://r2-pub.rork.com/generated-images/9facddea-2799-4085-a1f1-9d13a8f54c64.png', 'Cold water before warm thoughts. Plunge crew.', true),
  ('test-ivy',   'ivy@test.frisfocus.app',   'Ivy Nakamura', 'ivy_draws',   'https://r2-pub.rork.com/generated-images/91a022c9-7515-4cae-b145-d2c39f63d855.png', 'One sketch a day keeps the blank page away.', true),
  ('test-ruben', 'ruben@test.frisfocus.app', 'Ruben Ortiz',  'ruben_rides', 'https://r2-pub.rork.com/generated-images/e70218eb-322f-4ccb-907d-29d0598aff9a.png', 'Counting miles toward 1000. Golden hour rides.', true),
  ('test-amara', 'amara@test.frisfocus.app', 'Amara Diallo', 'amara_reads', 'https://r2-pub.rork.com/generated-images/f1499349-fa2c-4597-8e65-c649ca6848bd.png', '50 pages a night. Gentle, steady progress.', true)
on conflict (id) do update set
  name = excluded.name,
  username = excluded.username,
  avatar_url = excluded.avatar_url,
  bio = excluded.bio,
  is_test = true;

-- Two public circles owned by sims, discoverable + joinable
insert into circles (id, owner_id, name, type, timeframe_kind, visibility, join_rule, description)
values
  ('a1111111-1111-4111-8111-111111111111', 'test-maya', 'Sunrise Club', 'parallel', 'ongoing', 'public', 'open', 'Up with the light. Three small wins before the day starts.'),
  ('a2222222-2222-4222-8222-222222222222', 'test-ruben', '1000 Miles Together', 'collective', 'ongoing', 'public', 'open', 'Every mile counts — run, ride, or walk toward 1000 together.')
on conflict (id) do nothing;

update circles set collective_unit = 'miles', collective_target = 1000
  where id = 'a2222222-2222-4222-8222-222222222222' and collective_target is null;

insert into circle_members (circle_id, user_id, role) values
  ('a1111111-1111-4111-8111-111111111111', 'test-maya', 'owner'),
  ('a1111111-1111-4111-8111-111111111111', 'test-eli', 'member'),
  ('a1111111-1111-4111-8111-111111111111', 'test-sana', 'member'),
  ('a2222222-2222-4222-8222-222222222222', 'test-ruben', 'owner'),
  ('a2222222-2222-4222-8222-222222222222', 'test-maya', 'member'),
  ('a2222222-2222-4222-8222-222222222222', 'test-cole', 'member')
on conflict do nothing;

insert into circle_tasks (id, circle_id, title, position) values
  ('b1111111-1111-4111-8111-111111111101', 'a1111111-1111-4111-8111-111111111111', 'Up before 7', 0),
  ('b1111111-1111-4111-8111-111111111102', 'a1111111-1111-4111-8111-111111111111', 'Morning light walk', 1),
  ('b1111111-1111-4111-8111-111111111103', 'a1111111-1111-4111-8111-111111111111', 'No phone for the first hour', 2)
on conflict (id) do nothing;

-- A believable head start on the collective goal (idempotent guard)
insert into circle_contributions (circle_id, user_id, amount, note)
select v.circle_id::uuid, v.user_id, v.amount, v.note
from (values
  ('a2222222-2222-4222-8222-222222222222', 'test-ruben', 64.0, 'first century week'),
  ('a2222222-2222-4222-8222-222222222222', 'test-maya', 38.5, 'trail miles'),
  ('a2222222-2222-4222-8222-222222222222', 'test-cole', 21.0, 'lake loop walks')
) as v(circle_id, user_id, amount, note)
where not exists (
  select 1 from circle_contributions c
  where c.circle_id = 'a2222222-2222-4222-8222-222222222222'
);